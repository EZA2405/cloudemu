package serverkit

import (
	"encoding/json"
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

// BenchmarkSaveCPU measures a save after one S3 write while another service
// holds 100,000 records that did not change.
func BenchmarkSaveCPU(b *testing.B) {
	b.Run("DynamoDB", func(b *testing.B) { benchSave(b, fillDynamoDB) })
	b.Run("SQS", func(b *testing.B) { benchSave(b, fillSQS) })
}

const benchRecords = 100_000

func fillDynamoDB(b *testing.B, app *App) {
	b.Helper()

	const target, batch = "DynamoDB_20120810.", 25

	benchJSON(b, app, target+"CreateTable", `{"TableName":"bench","BillingMode":"PAY_PER_REQUEST",`+
		`"AttributeDefinitions":[{"AttributeName":"id","AttributeType":"S"}],"KeySchema":[{"AttributeName":"id","KeyType":"HASH"}]}`)

	for i := range benchRecords / batch {
		puts := make([]string, batch)
		for j := range puts {
			puts[j] = fmt.Sprintf(`{"PutRequest":{"Item":{"id":{"S":"item-%d-%d"},"text":{"S":"some text of an item"},"n":{"N":"%d"}}}}`, i, j, j)
		}

		benchJSON(b, app, target+"BatchWriteItem", `{"RequestItems":{"bench":[`+strings.Join(puts, ",")+`]}}`)
	}
}

func fillSQS(b *testing.B, app *App) {
	b.Helper()

	const target, batch = "AmazonSQS.", 10

	var queue struct{ QueueUrl string } //nolint:revive // the name on the wire

	if err := json.Unmarshal(benchJSON(b, app, target+"CreateQueue", `{"QueueName":"bench"}`), &queue); err != nil {
		b.Fatal(err)
	}

	for i := range benchRecords / batch {
		sends := make([]string, batch)
		for j := range sends {
			sends[j] = fmt.Sprintf(`{"Id":"%d","MessageBody":"some text of message %d"}`, j, i*batch+j)
		}

		benchJSON(b, app, target+"SendMessageBatch", fmt.Sprintf(`{"QueueUrl":%q,"Entries":[%s]}`, queue.QueueUrl, strings.Join(sends, ",")))
	}
}

func benchSave(b *testing.B, fill func(*testing.B, *App)) {
	b.Helper()

	app, err := New(&Config{
		Providers: []string{"aws"}, Host: "127.0.0.1", Ports: map[string]string{"aws": "0"},
		Admin: true, Out: io.Discard, Persist: true, StateFile: b.TempDir() + "/state.json",
		PersistStrategy: StrategyScheduled, PersistInterval: time.Hour,
	})
	if err != nil {
		b.Fatal(err)
	}

	b.Cleanup(func() { _ = app.state.Close() })

	fill(b, app)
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

func benchJSON(b *testing.B, app *App, target, body string) []byte {
	b.Helper()

	req := httptest.NewRequestWithContext(b.Context(), http.MethodPost, "/", strings.NewReader(body))
	req.Header.Set("Content-Type", "application/x-amz-json-1.0")
	req.Header.Set("X-Amz-Target", target)

	return benchServe(b, app, req)
}

func benchServe(b *testing.B, app *App, req *http.Request) []byte {
	b.Helper()

	rec := httptest.NewRecorder()
	app.backends["aws"].ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		b.Fatalf("%s %s = %d: %s", req.Method, req.URL, rec.Code, rec.Body)
	}

	return rec.Body.Bytes()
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
