package monitoring_test

import (
	"context"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/stackshy/cloudemu/v2"
	gcpserver "github.com/stackshy/cloudemu/v2/server/gcp"
	computedriver "github.com/stackshy/cloudemu/v2/services/compute/driver"
	mondriver "github.com/stackshy/cloudemu/v2/services/monitoring/driver"
)

func TestRevSeriesPages(t *testing.T) {
	p := cloudemu.NewGCP()
	ctx := context.Background()
	in, err := p.GCE.RunInstances(ctx, computedriver.InstanceConfig{ImageID: "debian-12", InstanceType: "e2-medium"}, 2)
	if err != nil {
		t.Fatal(err)
	}
	if err := p.GCE.StopInstances(ctx, []string{in[0].ID}); err != nil {
		t.Fatal(err)
	}
	if err := p.GCE.StartInstances(ctx, []string{in[0].ID}); err != nil {
		t.Fatal(err)
	}
	now := time.Now()
	for _, dims := range []map[string]string{{"a": "1"}, {"a": "1", "project_id": "mock-project"}, {"a": "2"}} {
		for i := range 3 {
			if err := p.CloudMonitoring.PutMetricData(ctx, []mondriver.MetricDatum{
				{Namespace: "custom.googleapis.com", MetricName: "m", Value: float64(i), Timestamp: now, Dimensions: dims},
				{Namespace: "custom.googleapis.com", MetricName: "m", Value: float64(i), Timestamp: now.Add(time.Second), Dimensions: dims},
			}); err != nil {
				t.Fatal(err)
			}
		}
	}
	ts := httptest.NewServer(gcpserver.New(gcpserver.Drivers{Monitoring: p.CloudMonitoring}))
	defer ts.Close()
	svc := newClient(t, ts)
	for _, m := range []string{"compute.googleapis.com/instance/cpu/utilization", "custom.googleapis.com/m"} {
		count := func(size int64) (n int) {
			tok := ""
			for range 100 {
				r, err := svc.Projects.TimeSeries.List("projects/mock-project").Filter(`metric.type="`+m+`"`).
					IntervalStartTime(now.Add(-time.Hour).UTC().Format(time.RFC3339)).
					IntervalEndTime(now.Add(time.Hour).UTC().Format(time.RFC3339)).PageSize(size).PageToken(tok).Do()
				if err != nil {
					t.Fatal(err)
				}
				for _, s := range r.TimeSeries {
					n += len(s.Points)
				}
				if tok = r.NextPageToken; tok == "" {
					return n
				}
			}
			return -1
		}
		full, one := count(1000), count(1)
		t.Logf("%s full %d paged %d", m, full, one)
		if full != one {
			t.Errorf("%s: full %d points, paged %d", m, full, one)
		}
	}
}
