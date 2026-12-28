package gcp

import (
	"context"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/stackshy/cloudemu/v2/config"
	computedriver "github.com/stackshy/cloudemu/v2/services/compute/driver"
	dbdriver "github.com/stackshy/cloudemu/v2/services/database/driver"
	mondriver "github.com/stackshy/cloudemu/v2/services/monitoring/driver"
	"github.com/stackshy/cloudemu/v2/services/resourcemanager/driver"
	"github.com/stackshy/cloudemu/v2/services/scope"
	sldriver "github.com/stackshy/cloudemu/v2/services/serverless/driver"
	sndriver "github.com/stackshy/cloudemu/v2/services/servicenetworking/driver"
	storagedriver "github.com/stackshy/cloudemu/v2/services/storage/driver"
	"github.com/stackshy/cloudemu/v2/internal/snapshot"
)

type probeEngine struct {
	mu   sync.Mutex
	data map[string][]byte
}

func (f *probeEngine) key(r config.StorageRef) string { return r.Bucket + "/" + r.Key + "/" + r.Version }
func (f *probeEngine) Put(_ context.Context, o config.StorageObject) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.data[f.key(config.StorageRef{Bucket: o.Bucket, Key: o.Key, Version: o.Version})] = o.Data
	return nil
}
func (f *probeEngine) Get(_ context.Context, r config.StorageRef) (config.StorageObject, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	return config.StorageObject{Bucket: r.Bucket, Key: r.Key, Data: f.data[f.key(r)]}, nil
}
func (f *probeEngine) Delete(_ context.Context, r config.StorageRef) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	delete(f.data, f.key(r))
	return nil
}
func (f *probeEngine) Exists(_ context.Context, r config.StorageRef) (bool, error) {
	f.mu.Lock()
	defer f.mu.Unlock()
	_, ok := f.data[f.key(r)]
	return ok, nil
}
func (f *probeEngine) Copy(_ context.Context, d, s config.StorageRef) error {
	f.mu.Lock()
	defer f.mu.Unlock()
	f.data[f.key(d)] = f.data[f.key(s)]
	return nil
}

func probeTick(t *testing.T, p *Provider, fc *config.FakeClock) {
	t.Helper()
	for _, s := range p.Tickables() {
		s.Tick(t.Context(), fc.Now())
	}
}

func probeProvider(t *testing.T, o ...config.Option) (*Provider, *config.FakeClock, *driver.Project) {
	t.Helper()
	fc := config.NewFakeClock(time.Date(2025, 6, 1, 12, 0, 0, 0, time.UTC))
	p := New(append([]config.Option{config.WithClock(fc), config.WithProjectID("own")}, o...)...)
	pr, err := p.ResourceManager.CreateProject(t.Context(), &driver.CreateProjectInput{ID: "proj-1"})
	must(t, err)
	return p, fc, pr
}

func purgeProj(t *testing.T, p *Provider, fc *config.FakeClock) {
	t.Helper()
	_, err := p.ResourceManager.DeleteProject(t.Context(), "proj-1")
	must(t, err)
	fc.Advance(31 * 24 * time.Hour)
	probeTick(t, p, fc)
	if _, err := p.ResourceManager.GetProject(t.Context(), "proj-1"); err == nil {
		t.Fatal("not purged")
	}
}

func TestProbePurgeEngineBodies(t *testing.T) {
	e := &probeEngine{data: map[string][]byte{}}
	p, fc, _ := probeProvider(t, config.WithStorageEngine(e))
	ctx := scope.WithProject(t.Context(), "proj-1")
	must(t, p.GCS.CreateBucket(ctx, "bkt"))
	must(t, p.GCS.PutObject(ctx, "bkt", "a", []byte("x"), "text/plain", nil))
	if pr, _ := p.GCS.BucketProject(ctx, "bkt"); pr != "proj-1" {
		t.Fatalf("setup: bucket project %q", pr)
	}
	if len(e.data) != 1 {
		t.Fatalf("setup: engine has %d", len(e.data))
	}
	purgeProj(t, p, fc)
	if _, err := p.GCS.ListObjects(ctx, "bkt", storagedriver.ListOptions{}); err == nil {
		t.Fatal("setup: bucket still there")
	}
	fc.Advance(48 * time.Hour)
	probeTick(t, p, fc)
	if len(e.data) != 0 {
		t.Errorf("LEAK engine still holds %d bodies of the purged project", len(e.data))
	}
}

func TestProbePurgeOtherLibraryNames(t *testing.T) {
	p, fc, _ := probeProvider(t)
	ctx := t.Context()
	must(t, p.Firestore.CreateTable(ctx, dbdriver.TableConfig{Name: "proj-1", PartitionKey: "id"}))
	must(t, p.Firestore.PutItem(ctx, "proj-1", map[string]any{"id": "1"}))
	must(t, p.CloudMonitoring.CreateAlarm(ctx, mondriver.AlarmConfig{Name: "proj-1 cpu high", Namespace: "n", MetricName: "m",
		ComparisonOperator: "GreaterThanThreshold", Threshold: 1, Period: 60, EvaluationPeriods: 1, Stat: "Average"}))
	purgeProj(t, p, fc)
	if _, err := p.Firestore.GetItem(ctx, "proj-1", map[string]any{"id": "1"}); err != nil {
		t.Errorf("TOOMUCH firestore table of project own: %v", err)
	}
	if a, err := p.CloudMonitoring.DescribeAlarms(ctx, []string{"proj-1 cpu high"}); err != nil || len(a) != 1 {
		t.Errorf("TOOMUCH alarm of project own: %v %v", a, err)
	}
}

func TestProbePurgeFunctionOfOther(t *testing.T) {
	p, fc, _ := probeProvider(t)
	ctx := t.Context()
	cf := sldriver.FunctionConfig{Name: "fn", Runtime: "go121", Handler: "h"}
	_, err := p.CloudFunctions.CreateFunction(ctx, cf)
	must(t, err)
	must(t, p.CloudFunctions.PutGen1Metadata(ctx, "projects/proj-1/locations/us-central1/functions/fn", sldriver.Gen1Metadata{}))
	must(t, p.CloudFunctions.DeleteFunction(ctx, "fn"))
	_, err = p.CloudFunctions.CreateFunction(ctx, cf)
	must(t, err)
	must(t, p.CloudFunctions.PutGen1Metadata(ctx, "projects/own/locations/us-central1/functions/fn", sldriver.Gen1Metadata{}))
	purgeProj(t, p, fc)
	if _, err := p.CloudFunctions.GetFunction(ctx, "fn"); err != nil {
		t.Errorf("TOOMUCH function of own: %v", err)
	}
}

func TestProbePurgeLeftovers(t *testing.T) {
	p, fc, pr := probeProvider(t)
	ctx := scope.WithProject(t.Context(), "proj-1")
	net := "projects/" + pr.Number + "/global/networks/default"
	_, err := p.ServiceNetworking.Connect(ctx, sndriver.ConnectionConfig{Service: "servicenetworking.googleapis.com", Network: net, ReservedPeeringRanges: []string{"r"}})
	must(t, err)
	_, err = p.GCE.RunInstances(ctx, computedriver.InstanceConfig{ImageID: "debian-12", InstanceType: "e2-micro"}, 2)
	must(t, err)
	purgeProj(t, p, fc)
	c, err := p.ServiceNetworking.Mock.ListConnections(ctx, net)
	if len(c) != 0 {
		t.Errorf("LEFT connection %v %v", c, err)
	}
	for _, s := range []struct {
		n string
		s snapshot.Snapshottable
	}{{"gce", p.GCE.Mock}, {"vpc", p.VPC.Mock}, {"iam", p.IAM.Mock}, {"lb", p.LB.Mock}, {"mon", p.CloudMonitoring.Mock}, {"log", p.CloudLogging.Mock}} {
		fz, err := s.s.Snapshot(t.Context(), snapshot.Options{})
		must(t, err)
		seg, err := snapshot.Encode(t.Context(), fz, nil)
		must(t, err)
		raw := []byte(seg.State)
		if i := strings.Index(string(raw), "proj-1"); i >= 0 {
			t.Logf("LEFT in %s: ...%s", s.n, string(raw)[max(0, i-200):min(len(raw), i+200)])
		}
	}
}

func TestProbeClockSurvivesRestart(t *testing.T) {
	p, fc, _ := probeProvider(t)
	ctx := scope.WithProject(t.Context(), "proj-1")
	must(t, p.GCS.CreateBucket(ctx, "bkt"))
	_, err := p.ResourceManager.DeleteProject(ctx, "proj-1")
	must(t, err)
	fc.Advance(20 * 24 * time.Hour)
	p2 := New(config.WithClock(fc), config.WithProjectID("own"))
	for _, m := range [][2]snapshot.Snapshottable{{p.ResourceManager.Mock, p2.ResourceManager.Mock}, {p.GCS.Mock, p2.GCS.Mock}} {
		fz, err := m[0].Snapshot(ctx, snapshot.Options{})
		must(t, err)
		seg, err := snapshot.Encode(ctx, fz, nil)
		must(t, err)
		must(t, m[1].Restore(ctx, seg))
	}
	probeTick(t, p2, fc)
	if _, err := p2.GCS.Mock.BucketProject(ctx, "bkt"); err != nil {
		t.Errorf("too early %v", err)
	}
	fc.Advance(11 * 24 * time.Hour)
	probeTick(t, p2, fc)
	if _, err := p2.GCS.Mock.BucketProject(ctx, "bkt"); err == nil {
		t.Error("bucket survived 31 days after restart")
	}
}
