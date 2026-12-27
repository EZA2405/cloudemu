package serverkit

import (
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
	"time"
)

// BenchmarkServeS3Get measures one S3 GetObject through the whole serve
// handler chain, and reports the p50 and p99 latency, so a change to the
// per-request wrappers shows up as a number.
func BenchmarkServeS3Get(b *testing.B) {
	app, err := New(&Config{
		Providers: []string{"aws"}, Host: "127.0.0.1", Ports: map[string]string{"aws": "0"},
		Admin: true, Out: io.Discard,
	})
	if err != nil {
		b.Fatal(err)
	}

	srv := httptest.NewServer(app.handlerFor(app.backends["aws"], nil))
	defer srv.Close()

	for _, path := range []string{"/bench", "/bench/key"} {
		benchDo(b, srv.Client(), http.MethodPut, srv.URL+path, "object body")
	}

	lat := make([]time.Duration, 0, b.N)

	b.ResetTimer()

	for range b.N {
		start := time.Now()

		benchDo(b, srv.Client(), http.MethodGet, srv.URL+"/bench/key", "")

		lat = append(lat, time.Since(start))
	}

	b.StopTimer()

	slices.Sort(lat)
	b.ReportMetric(float64(lat[len(lat)/2].Microseconds()), "p50-us")
	b.ReportMetric(float64(lat[len(lat)*99/100].Microseconds()), "p99-us")
}

// BenchmarkSaveCPU measures a save after one S3 write while DynamoDB holds
// 100,000 items that did not change.
func BenchmarkSaveCPU(b *testing.B) {
	const (
		batches   = 4000
		batchSize = 25
	)

	app, err := New(&Config{
		Providers: []string{"aws"}, Host: "127.0.0.1", Ports: map[string]string{"aws": "0"},
		Admin: true, Out: io.Discard, Persist: true, StateFile: b.TempDir() + "/state.json",
		PersistStrategy: StrategyScheduled, PersistInterval: time.Hour,
	})
	if err != nil {
		b.Fatal(err)
	}

	b.Cleanup(func() { _ = app.state.Close() })

	benchDynamo(b, app, "CreateTable", `{"TableName":"bench","BillingMode":"PAY_PER_REQUEST",`+
		`"AttributeDefinitions":[{"AttributeName":"id","AttributeType":"S"}],"KeySchema":[{"AttributeName":"id","KeyType":"HASH"}]}`)

	for i := range batches {
		puts := make([]string, batchSize)
		for j := range puts {
			puts[j] = fmt.Sprintf(`{"PutRequest":{"Item":{"id":{"S":"item-%d-%d"},"text":{"S":"some text of an item"},"n":{"N":"%d"}}}}`, i, j, j)
		}

		benchDynamo(b, app, "BatchWriteItem", `{"RequestItems":{"bench":[`+strings.Join(puts, ",")+`]}}`)
	}

	benchServe(b, app, httptest.NewRequestWithContext(b.Context(), http.MethodPut, "/bench", http.NoBody))

	if err := app.saveState(b.Context(), true); err != nil {
		b.Fatal(err)
	}

	for i := 0; b.Loop(); i++ {
		body := strings.NewReader(fmt.Sprintf("object body %d", i))
		benchServe(b, app, httptest.NewRequestWithContext(b.Context(), http.MethodPut, "/bench/key", body))

		if err := app.saveState(b.Context(), true); err != nil {
			b.Fatal(err)
		}
	}
}

func benchDynamo(b *testing.B, app *App, op, body string) {
	b.Helper()

	req := httptest.NewRequestWithContext(b.Context(), http.MethodPost, "/", strings.NewReader(body))
	req.Header.Set("Content-Type", "application/x-amz-json-1.0")
	req.Header.Set("X-Amz-Target", "DynamoDB_20120810."+op)
	benchServe(b, app, req)
}

func benchServe(b *testing.B, app *App, req *http.Request) {
	b.Helper()

	rec := httptest.NewRecorder()
	app.backends["aws"].ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		b.Fatalf("%s %s = %d: %s", req.Method, req.URL, rec.Code, rec.Body)
	}
}

func benchDo(b *testing.B, c *http.Client, method, url, body string) {
	b.Helper()

	req, err := http.NewRequestWithContext(b.Context(), method, url, strings.NewReader(body))
	if err != nil {
		b.Fatal(err)
	}

	resp, err := c.Do(req)
	if err != nil {
		b.Fatal(err)
	}

	defer resp.Body.Close()

	if _, err := io.Copy(io.Discard, resp.Body); err != nil {
		b.Fatal(err)
	}

	if resp.StatusCode != http.StatusOK {
		b.Fatalf("%s %s = %d", method, url, resp.StatusCode)
	}
}
