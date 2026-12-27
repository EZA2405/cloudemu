package serverkit

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"runtime"
	"runtime/pprof"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/aws/aws-sdk-go-v2/service/sqs"
)

func gateCall(ctx context.Context, h *http.Client, m, url string, body []byte) (int, []byte, error) {
	req, err := http.NewRequestWithContext(ctx, m, url, bytes.NewReader(body))
	if err != nil {
		return 0, nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer x")
	resp, err := h.Do(req)
	if err != nil {
		return 0, nil, err
	}
	defer resp.Body.Close()
	b, err := io.ReadAll(resp.Body)
	return resp.StatusCode, b, err
}

func TestGateChaosRace(t *testing.T) {
	path := filepath.Join(t.TempDir(), "state.json")
	cfg := carriedConfig(path, "aws", "gcp", "azure")
	cfg.PersistStrategy = StrategyOnRequest
	cfg.TickInterval = 20 * time.Millisecond
	cfg.AzureSubscriptions = []string{"00000000-0000-0000-0000-000000000000"}
	var out bytes.Buffer
	var mu sync.Mutex
	cfg.Out = writerFunc(func(p []byte) (int, error) { mu.Lock(); defer mu.Unlock(); return out.Write(p) })
	app := newTestApp(t, *cfg)
	urls := map[string]string{}
	var srvs []*httptest.Server
	for _, p := range []string{"aws", "gcp", "azure"} {
		s := httptest.NewServer(app.handlerFor(app.backends[p], app.seedFor(p)))
		srvs = append(srvs, s)
		urls[p] = s.URL
	}
	ctx := t.Context()
	bundle, err := bundleOf(app)
	if err != nil {
		t.Fatal(err)
	}
	app.flusher.Start()
	app.ticker.start()
	base := runtime.NumGoroutine()
	work, stop := context.WithTimeout(ctx, 60*time.Second)
	defer stop()
	var wg sync.WaitGroup
	counts := map[string]*[3]atomic.Int64{}
	worst := map[string]*atomic.Int64{}
	loop := func(name string, pause time.Duration, fn func(n int) (int, []byte, error)) {
		c, w := &[3]atomic.Int64{}, &atomic.Int64{}
		counts[name], worst[name] = c, w
		wg.Go(func() {
			for n := 0; work.Err() == nil; n++ {
				at := time.Now()
				code, body, err := fn(n)
				if d := time.Since(at).Milliseconds(); d > w.Load() {
					w.Store(d)
				}
				switch {
				case work.Err() != nil:
				case err != nil:
					t.Errorf("%s: %v", name, err)
					return
				case code >= 500:
					if c[2].Add(1) <= 3 {
						t.Logf("%s: %d %s", name, code, body)
					}
				case code >= 400:
					c[1].Add(1)
				default:
					c[0].Add(1)
				}
				time.Sleep(pause)
			}
		})
	}
	h := &http.Client{Transport: &http.Transport{MaxIdleConnsPerHost: 64}}
	admin := func(m, p string, body []byte) func(int) (int, []byte, error) {
		return func(int) (int, []byte, error) { return gateCall(ctx, h, m, urls["aws"]+"/_cloudemu/"+p, body) }
	}
	for i := range 3 {
		c := awsClientsFor(urls["aws"])
		loop(fmt.Sprintf("aws%d", i), 0, func(n int) (int, []byte, error) {
			name := fmt.Sprintf("w%d-%d", i, n%50)
			code := 200
			if _, err := c.s3.CreateBucket(ctx, &s3.CreateBucketInput{Bucket: aws.String(name)}); err != nil {
				code = 400
			}
			_, _ = c.s3.PutObject(ctx, &s3.PutObjectInput{Bucket: aws.String(name), Key: aws.String("k"), Body: strings.NewReader(name)})
			if q, err := c.sqs.CreateQueue(ctx, &sqs.CreateQueueInput{QueueName: aws.String(name)}); err == nil {
				_, _ = c.sqs.SendMessage(ctx, &sqs.SendMessageInput{QueueUrl: q.QueueUrl, MessageBody: aws.String("m")})
				_, _ = c.sqs.ReceiveMessage(ctx, &sqs.ReceiveMessageInput{QueueUrl: q.QueueUrl, WaitTimeSeconds: 1})
			}
			return code, nil, nil
		})
	}
	loop("gcp", 0, func(n int) (int, []byte, error) {
		_, _, _ = gateCall(ctx, h, "PUT", urls["gcp"]+fmt.Sprintf("/v1/projects/mock-project/topics/topic%d", n%50), []byte(`{}`))
		return gateCall(ctx, h, "POST", urls["gcp"]+"/storage/v1/b?project=mock-project", []byte(fmt.Sprintf(`{"name":"b%d"}`, n%50)))
	})
	loop("azure", 0, func(n int) (int, []byte, error) {
		return gateCall(ctx, h, "PUT", urls["azure"]+fmt.Sprintf("/subscriptions/00000000-0000-0000-0000-000000000000/resourcegroups/rg%d?api-version=2021-04-01", n%50), []byte(`{"location":"eastus"}`))
	})
	loop("export", 5*time.Millisecond, func(int) (int, []byte, error) {
		code, b, err := gateCall(ctx, h, "GET", urls["aws"]+"/_cloudemu/snapshot", nil)
		if err == nil && code == 200 && !json.Valid(b) {
			return 0, nil, fmt.Errorf("export is not JSON: %d bytes", len(b))
		}
		return code, b, err
	})
	loop("reset", 40*time.Millisecond, admin("POST", "reset", nil))
	loop("restore", 30*time.Millisecond, admin("POST", "snapshot", bundle))
	loop("badrestore", 30*time.Millisecond, admin("POST", "snapshot", bundle[:len(bundle)/2]))
	loop("named", 30*time.Millisecond, func(n int) (int, []byte, error) {
		_, _, _ = gateCall(ctx, h, "POST", urls["gcp"]+"/_cloudemu/snapshot/x", nil)
		c, b, err := gateCall(ctx, h, "POST", urls["azure"]+"/_cloudemu/snapshot/x/rewind", nil)
		_, _, _ = gateCall(ctx, h, "DELETE", urls["aws"]+"/_cloudemu/snapshot/x", nil)
		return c, b, err
	})
	loop("health", 10*time.Millisecond, admin("GET", "health", nil))
	done := make(chan struct{})
	go func() { wg.Wait(); close(done) }()
	select {
	case <-done:
	case <-time.After(120 * time.Second):
		var b bytes.Buffer
		_ = pprof.Lookup("goroutine").WriteTo(&b, 1)
		t.Fatalf("deadlock\n%s", b.String()[:min(b.Len(), 30000)])
	}
	for n, c := range counts {
		t.Logf("GATE %s: ok=%d 4xx=%d 5xx=%d worst=%dms", n, c[0].Load(), c[1].Load(), c[2].Load(), worst[n].Load())
	}
	h.CloseIdleConnections()
	http.DefaultClient.CloseIdleConnections()
	for _, s := range srvs {
		s.CloseClientConnections()
	}
	for i := 0; i < 50 && runtime.NumGoroutine() > base+2; i++ {
		time.Sleep(100 * time.Millisecond)
	}
	var gb bytes.Buffer
	_ = pprof.Lookup("goroutine").WriteTo(&gb, 1)
	t.Logf("GATE goroutines before %d after %d", base, runtime.NumGoroutine())
	if runtime.NumGoroutine() > base+10 {
		t.Logf("%s", gb.String()[:min(gb.Len(), 9000)])
	}
	for _, s := range srvs {
		s.Close()
	}
	if err := app.shutdown(nil); err != nil {
		t.Errorf("shutdown: %v", err)
	}
	fields, ok := app.flusher.health()
	mu.Lock()
	t.Logf("GATE health %v %v; out %.3000s", fields, ok, out.String())
	mu.Unlock()
	again := newTestApp(t, *cfg)
	a, err := bundleOf(again)
	if err != nil {
		t.Fatal(err)
	}
	b, _ := bundleOf(app)
	t.Logf("GATE reopened: %d bytes, was %d", len(a), len(b))
}

type writerFunc func([]byte) (int, error)

func (f writerFunc) Write(p []byte) (int, error) { return f(p) }

// Failed saves: the state directory can be written, the manifest can not.
func TestGateFailedSavesGrow(t *testing.T) {
	dir := t.TempDir()
	path := filepath.Join(dir, "state.json")
	cfg := carriedConfig(path, "aws")
	cfg.PersistStrategy = StrategyManual
	app := newTestApp(t, *cfg)
	ctx := t.Context()
	st := app.backend("aws").Seed.Storage
	if err := st.CreateBucket(ctx, "b"); err != nil {
		t.Fatal(err)
	}
	if err := app.saveState(ctx, true); err != nil {
		t.Fatal(err)
	}
	size := func() (n, bytes int64) {
		_ = filepath.WalkDir(path+".d", func(_ string, e os.DirEntry, _ error) error {
			if fi, err := e.Info(); err == nil && !e.IsDir() {
				n++
				bytes += fi.Size()
			}
			return nil
		})
		return n, bytes
	}
	_ = os.Chmod(dir, 0o555)
	defer os.Chmod(dir, 0o755)
	for i := range 40 {
		if err := st.PutObject(ctx, "b", "k", bytes.Repeat([]byte{byte(i)}, 1<<20), "", nil); err != nil {
			t.Fatal(err)
		}
		err := app.saveState(ctx, true)
		if i%13 == 0 {
			n, b := size()
			t.Logf("GATE failed save %d: %v; files %d bytes %d", i, err, n, b)
		}
	}
	_ = os.Chmod(dir, 0o755)
	if err := app.saveState(ctx, true); err != nil {
		t.Fatal(err)
	}
	n, b := size()
	t.Logf("GATE after a good save: files %d bytes %d", n, b)
}

// A seed that fails half way has written state.
func TestGatePartialSeed(t *testing.T) {
	path := filepath.Join(t.TempDir(), "state.json")
	app := newTestApp(t, *carriedConfig(path, "aws"))
	srv := httptest.NewServer(app.handlerFor(app.backends["aws"], app.seedFor("aws")))
	defer srv.Close()
	if err := app.saveState(t.Context(), true); err != nil {
		t.Fatal(err)
	}
	app.flusher.dirty.Store(false)
	code, body := postAdmin(t, srv, "seed", []byte(`{"buckets":[{"name":"one"},{"name":"one"}]}`))
	bs, _ := app.backend("aws").Seed.Storage.ListBuckets(t.Context())
	t.Logf("GATE seed: %d %s; buckets now %d; save due %v", code, body, len(bs), app.flusher.dirty.Load())
}
