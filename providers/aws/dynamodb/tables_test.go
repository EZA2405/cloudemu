package dynamodb

import (
	"context"
	"encoding/json"
	"slices"
	"strings"
	"sync"
	"testing"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/internal/snapshot"
	"github.com/stackshy/cloudemu/v2/internal/snapshot/snapshottest"
	"github.com/stackshy/cloudemu/v2/services/database/driver"
)

func updateTable(t *testing.T, m *Mock, table string, u *driver.TableUpdate) *driver.TableConfig {
	t.Helper()

	cfg, err := m.UpdateTable(context.Background(), table, u)
	requireNoError(t, err)

	return cfg
}

func wantRefusal(t *testing.T, err error, code cerrors.Code, text string) {
	t.Helper()

	if cerrors.GetCode(err) != code || !strings.Contains(err.Error(), text) {
		t.Errorf("err = %v, want %v with %q", err, code, text)
	}
}

func TestValidateTable(t *testing.T) {
	good := func() *driver.TableRequest {
		return &driver.TableRequest{
			Table: driver.TableConfig{
				Name: "orders", PartitionKey: "id", ReadCapacityUnits: 1, WriteCapacityUnits: 1,
				Attributes: []driver.AttributeDef{{Name: "id", Type: "S"}},
			},
			KeyAttributes: []string{"id"},
		}
	}

	m := newTestMock()
	requireNoError(t, m.ValidateTable(context.Background(), good()))

	for text, edit := range map[string]func(*driver.TableRequest){
		"greater than or equal to 3":  func(r *driver.TableRequest) { r.Table.Name = "ab" },
		"less than or equal to 255":   func(r *driver.TableRequest) { r.Table.Name = strings.Repeat("a", 256) },
		"regular expression pattern":  func(r *driver.TableRequest) { r.Table.Name = "a b" },
		"Missing attributes: other":   func(r *driver.TableRequest) { r.KeyAttributes = []string{"id", "other"} },
		"does not exactly match":      func(r *driver.TableRequest) { r.KeyAttributes = nil },
		"must be specified when":      func(r *driver.TableRequest) { r.IndexThroughput = []driver.Throughput{{}} },
		"readCapacityUnits":           func(r *driver.TableRequest) { r.Table.ReadCapacityUnits = 0 },
		"writeCapacityUnits":          func(r *driver.TableRequest) { r.Table.WriteCapacityUnits = -1 },
		"Neither ReadCapacityUnits n": func(r *driver.TableRequest) { r.Table.BillingMode = billingPayPerRequest },
	} {
		req := good()
		edit(req)
		wantRefusal(t, m.ValidateTable(context.Background(), req), cerrors.InvalidArgument, text)
	}
}

func TestTableDefaults(t *testing.T) {
	m, ctx := newTestMock(), context.Background()
	mine := []driver.GSIConfig{{Name: "g", PartitionKey: "x"}}

	requireNoError(t, m.CreateTable(ctx, driver.TableConfig{
		Name: "t", PartitionKey: "pk", GSIs: mine, LSIs: []driver.LSIConfig{{Name: "l", SortKey: "y"}},
	}))
	assertEqual(t, "", mine[0].Projection)
	checkTableDefaults(t, m)

	backup, err := m.CreateBackup(ctx, "t", "b")
	requireNoError(t, err)

	// A state saved before the defaults were stored lacks them.
	seg, err := snapshottest.Take(ctx, m, snapshot.Options{})
	requireNoError(t, err)

	old := string(seg.State)
	for _, set := range []string{`"BillingMode":"PROVISIONED"`, `"TableClass":"STANDARD"`, `"Projection":"ALL"`} {
		if !strings.Contains(old, set) {
			t.Fatalf("the state has no %s", set)
		}

		old = strings.ReplaceAll(old, set, set[:strings.Index(set, ":")]+`:""`)
	}

	seg.State = json.RawMessage(old)
	restored := newTestMock()
	requireNoError(t, restored.Restore(ctx, seg))
	checkTableDefaults(t, restored)

	info, err := restored.DescribeBackup(ctx, backup.BackupArn)
	requireNoError(t, err)
	assertEqual(t, billingProvisioned, info.SourceTable.BillingMode)
}

func checkTableDefaults(t *testing.T, m *Mock) {
	t.Helper()

	cfg, err := m.DescribeTable(context.Background(), "t")
	requireNoError(t, err)
	assertEqual(t, billingProvisioned, cfg.BillingMode)
	assertEqual(t, tableClassStandard, cfg.TableClass)
	assertEqual(t, projectionAll, cfg.GSIs[0].Projection)
	assertEqual(t, projectionAll, cfg.LSIs[0].Projection)
}

func TestUpdateTableRefusals(t *testing.T) {
	m, ctx := newTestMock(), context.Background()
	requireNoError(t, m.CreateTable(ctx, driver.TableConfig{
		Name: "fixed", PartitionKey: "id", ReadCapacityUnits: 2, WriteCapacityUnits: 3,
	}))
	requireNoError(t, m.CreateTable(ctx, driver.TableConfig{
		Name: "demand", PartitionKey: "id", BillingMode: billingPayPerRequest, GSIs: []driver.GSIConfig{{Name: "by-x", PartitionKey: "x"}},
	}))

	defs := []driver.AttributeDef{{Name: "x", Type: "S"}}
	index := func(name string, units driver.Throughput) driver.IndexUpdate {
		return driver.IndexUpdate{Create: &driver.GSIConfig{Name: name, PartitionKey: "x"}, Throughput: units}
	}
	one := driver.Throughput{Read: 1, Write: 1}

	for _, tc := range []struct {
		name, table string
		update      driver.TableUpdate
		code        cerrors.Code
		text        string
	}{
		{"no table", "none", driver.TableUpdate{TableClass: "STANDARD"}, cerrors.NotFound, "table none not found"},
		{"key not defined", "fixed", driver.TableUpdate{Indexes: []driver.IndexUpdate{index("n", one)}},
			cerrors.InvalidArgument, "Missing attributes: x"},
		{"index capacity", "fixed", driver.TableUpdate{Attributes: defs, Indexes: []driver.IndexUpdate{index("n", driver.Throughput{})}},
			cerrors.InvalidArgument, "must be specified when"},
		{"index capacity on demand", "demand", driver.TableUpdate{Attributes: defs, Indexes: []driver.IndexUpdate{index("n", one)}},
			cerrors.InvalidArgument, "Neither ReadCapacityUnits"},
		{"index exists", "demand", driver.TableUpdate{Attributes: defs, Indexes: []driver.IndexUpdate{index("by-x", driver.Throughput{})}},
			cerrors.AlreadyExists, "index by-x already exists"},
		{"index without a name", "demand", driver.TableUpdate{Attributes: defs, Indexes: []driver.IndexUpdate{index("", driver.Throughput{})}},
			cerrors.InvalidArgument, "index name must not be empty"},
		{"index missing", "fixed", driver.TableUpdate{Throughput: &driver.Throughput{Read: 9}, Indexes: []driver.IndexUpdate{{Delete: "n"}}},
			cerrors.NotFound, "index n not found"},
		{"capacity on demand", "demand", driver.TableUpdate{Throughput: &one}, cerrors.InvalidArgument, "Neither ReadCapacityUnits"},
		{"no capacity", "demand", driver.TableUpdate{BillingMode: billingProvisioned}, cerrors.InvalidArgument, "must be specified when"},
		{"negative", "fixed", driver.TableUpdate{Throughput: &driver.Throughput{Read: -1}}, cerrors.InvalidArgument, "'-1'"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			_, err := m.UpdateTable(ctx, tc.table, &tc.update)
			wantRefusal(t, err, tc.code, tc.text)
		})
	}

	// A refused update changes nothing.
	cfg, err := m.DescribeTable(ctx, "fixed")
	requireNoError(t, err)
	assertEqual(t, int64(2), cfg.ReadCapacityUnits)
}

func TestUpdateTableAppliesAll(t *testing.T) {
	m, ctx := newTestMock(), context.Background()
	requireNoError(t, m.CreateTable(ctx, driver.TableConfig{
		Name: "t", PartitionKey: "id", ReadCapacityUnits: 2, WriteCapacityUnits: 3,
		Attributes: []driver.AttributeDef{{Name: "id", Type: "S"}, {Name: "a", Type: "S"}},
		GSIs:       []driver.GSIConfig{{Name: "by-a", PartitionKey: "a"}},
	}))
	requireNoError(t, m.PutItem(ctx, "t", map[string]any{"id": "1", "a": "a", "b": "b"}))

	before, err := m.DescribeTable(ctx, "t")
	requireNoError(t, err)

	on := true
	cfg := updateTable(t, m, "t", &driver.TableUpdate{
		Throughput: &driver.Throughput{Read: 5}, TableClass: "STANDARD_INFREQUENT_ACCESS", DeletionProtection: &on,
		Attributes: []driver.AttributeDef{{Name: "b", Type: "S"}},
		Indexes: []driver.IndexUpdate{
			{Delete: "by-a"},
			{Create: &driver.GSIConfig{Name: "by-b", PartitionKey: "b"}, Throughput: driver.Throughput{Read: 1, Write: 1}},
		},
		Stream: &driver.StreamConfig{Enabled: true, ViewType: ViewNewAndOld},
	})

	assertEqual(t, int64(5), cfg.ReadCapacityUnits)
	assertEqual(t, int64(3), cfg.WriteCapacityUnits)
	assertEqual(t, "STANDARD_INFREQUENT_ACCESS", cfg.TableClass)
	assertEqual(t, true, cfg.DeletionProtectionEnabled)
	assertEqual(t, true, slices.Equal(cfg.Attributes, []driver.AttributeDef{{Name: "id", Type: "S"}, {Name: "b", Type: "S"}}))
	assertEqual(t, 1, len(cfg.GSIs))
	assertEqual(t, projectionAll, cfg.GSIs[0].Projection)
	assertEqual(t, "by-a", before.GSIs[0].Name)

	found, err := m.Query(ctx, driver.QueryInput{
		Table: "t", IndexName: "by-b", KeyCondition: driver.KeyCondition{PartitionKey: "b", PartitionVal: "b"},
	})
	requireNoError(t, err)
	assertEqual(t, 1, len(found.Items))

	byStream, err := m.FindStream(ctx, cfg.StreamArn)
	requireNoError(t, err)
	assertEqual(t, "t", byStream.Name)

	updateTable(t, m, "t", &driver.TableUpdate{Stream: &driver.StreamConfig{}})

	_, err = m.FindStream(ctx, cfg.StreamArn)
	wantRefusal(t, err, cerrors.NotFound, "not found")
}

func TestUpdateTableConcurrent(t *testing.T) {
	m, ctx := newTestMock(), context.Background()
	requireNoError(t, m.CreateTable(ctx, driver.TableConfig{Name: "t", PartitionKey: "id", BillingMode: billingPayPerRequest}))

	var wg sync.WaitGroup

	for _, name := range []string{"a", "b", "c", "d"} {
		wg.Go(func() {
			update := driver.TableUpdate{
				Attributes: []driver.AttributeDef{{Name: name, Type: "S"}},
				Indexes:    []driver.IndexUpdate{{Create: &driver.GSIConfig{Name: name, PartitionKey: name}}},
			}
			if _, err := m.UpdateTable(ctx, "t", &update); err != nil {
				t.Error(err)
			}

			if cfg, err := m.DescribeTable(ctx, "t"); err != nil || !cfg.HasGSI(name) {
				t.Errorf("index %s: %v, %v", name, cfg, err)
			}
		})
	}

	wg.Wait()

	cfg, err := m.DescribeTable(ctx, "t")
	requireNoError(t, err)
	assertEqual(t, 4, len(cfg.GSIs))
	assertEqual(t, 4, len(cfg.Attributes))
}
