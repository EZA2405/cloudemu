package zzprobe

import (
	"context"
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/stackshy/cloudemu/v2/config"
	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/features/inject"
	"github.com/stackshy/cloudemu/v2/features/ratelimit"
	"github.com/stackshy/cloudemu/v2/features/recorder"
	azp "github.com/stackshy/cloudemu/v2/providers/azure"
	gcpp "github.com/stackshy/cloudemu/v2/providers/gcp"
	ocip "github.com/stackshy/cloudemu/v2/providers/oci"
	azs "github.com/stackshy/cloudemu/v2/server/azure"
	gcps "github.com/stackshy/cloudemu/v2/server/gcp"
	ocis "github.com/stackshy/cloudemu/v2/server/oci"
)

func do(t *testing.T, h http.Handler, m, u, body string) string {
	t.Helper()
	r := httptest.NewRequest(m, u, strings.NewReader(body))
	r.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	h.ServeHTTP(w, r)
	b, _ := io.ReadAll(w.Body)
	s := string(b)
	if len(s) > 260 { s = s[:260] }
	t.Logf("%s %s -> %d %s", m, u, w.Code, strings.ReplaceAll(s, "\n", " "))
	return s
}

func ops(t *testing.T, rec *recorder.Recorder, what string) {
	for _, c := range rec.Calls() { t.Logf("  [%s] chain: %s.%s err=%v", what, c.Service, c.Operation, c.Error) }
	rec.Reset()
}

const bucket = `{"name":"b1","compartmentId":"` + config.DefaultTenancyOCID + `"}`

func TestOCILimit(t *testing.T) {
	clk := config.NewFakeClock(config.RealClock{}.Now())
	for _, burst := range []int{1, 2} {
		p := ocip.New(config.WithClock(clk), config.WithInterceptors(ratelimit.New(0.0001, burst, clk)))
		h := ocis.New(ocis.DriversFrom(p))
		t.Logf("burst %d", burst)
		do(t, h, "POST", "/n/30aa137d4542/b", bucket)
	}
}

func TestOCIInject(t *testing.T) {
	rec, inj := recorder.New(config.RealClock{}), inject.NewInjector()
	p := ocip.New(config.WithInterceptors(rec, inj))
	h := ocis.New(ocis.DriversFrom(p))
	do(t, h, "GET", "/n", "")
	ops(t, rec, "get ns")
	inj.Set(inject.Rule{Operation: "GetCompartment"}, cerrors.New(cerrors.Throttled, "injected"), inject.NewCountdown(1))
	do(t, h, "POST", "/n/30aa137d4542/b", bucket)
	ops(t, rec, "create bucket")
}

func TestGCS(t *testing.T) {
	rec, inj := recorder.New(config.RealClock{}), inject.NewInjector()
	p := gcpp.New(config.WithProjectID("proj-a"), config.WithInterceptors(rec, inj))
	h := gcps.New(gcps.DriversFrom(p))
	do(t, h, "PUT", "/v1/projects/proj-a/topics/topic1", "{}")
	do(t, h, "PUT", "/v1/projects/proj-a/subscriptions/sub1", `{"topic":"projects/proj-a/topics/topic1"}`)
	do(t, h, "POST", "/storage/v1/b?project=proj-a", `{"name":"bkt-a"}`)
	do(t, h, "POST", "/storage/v1/b/bkt-a/notificationConfigs", `{"topic":"//pubsub.googleapis.com/projects/proj-a/topics/topic1","payload_format":"NONE"}`)
	rec.Reset()
	if err := p.GCS.PutObject(context.Background(), "bkt-a", "lib.txt", []byte("x"), "text/plain", nil); err != nil { t.Log("lib put", err) }
	ops(t, rec, "library PutObject")
	do(t, h, "POST", "/v1/projects/proj-a/subscriptions/sub1:pull", `{"maxMessages":10,"returnImmediately":true}`)
	rec.Reset()
	do(t, h, "POST", "/upload/storage/v1/b/bkt-a/o?uploadType=media&name=wire.txt", "x")
	ops(t, rec, "wire object insert")
	inj.Set(inject.Rule{Operation: "PublishEvent"}, cerrors.New(cerrors.Unavailable, "pubsub down"), inject.NewCountdown(9))
	do(t, h, "POST", "/upload/storage/v1/b/bkt-a/o?uploadType=media&name=lost.txt", "x")
	ops(t, rec, "wire insert, pubsub PublishEvent injected")
	do(t, h, "POST", "/v1/projects/proj-a/subscriptions/sub1:pull", `{"maxMessages":10,"returnImmediately":true}`)
}

func TestGates(t *testing.T) {
	rec := recorder.New(config.RealClock{})
	p := azp.New(config.WithInterceptors(rec))
	h := azs.New(azs.DriversFrom(p))
	sub := "/subscriptions/" + config.NewOptions().AccountID
	do(t, h, "GET", sub+"/resourceGroups/rg1/providers/Microsoft.Compute/virtualMachines/vm1?api-version=2024-07-01", "")
	ops(t, rec, "azure vm get")
	g := gcpp.New(config.WithProjectID("proj-a"), config.WithInterceptors(rec))
	gh := gcps.New(gcps.DriversFrom(g))
	do(t, gh, "GET", "/v1/projects/proj-a/topics/none", "")
	ops(t, rec, "gcp topic get")
	do(t, gh, "PUT", "/v1/projects/proj-a/topics/topic2", "{}")
	ops(t, rec, "gcp topic create")
}
