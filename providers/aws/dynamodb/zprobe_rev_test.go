package dynamodb

import (
	"context"
	"testing"
	"time"

	"github.com/stackshy/cloudemu/v2/services/database/driver"
)

type probeInvoker struct{ m *Mock }

func (p *probeInvoker) DeliverEventSourceBatch(ctx context.Context, _ string, _ []byte) (bool, error) {
	return true, p.m.PutItem(ctx, "audit", map[string]any{"pk": "1"})
}

func TestProbeRawTransactWrite(t *testing.T) {
	m := newTestMock()
	ctx := context.Background()
	m.SetStreamInvoker(&probeInvoker{m})
	_ = m.CreateTable(ctx, driver.TableConfig{Name: "audit", PartitionKey: "pk"})
	_ = m.CreateTable(ctx, driver.TableConfig{Name: "s", PartitionKey: "pk", StreamEnabled: true, StreamViewType: ViewNewAndOld})
	done := make(chan error, 1)
	go func() { done <- m.TransactWriteItems(ctx, "s", []map[string]any{{"pk": "a"}}, nil) }()
	select {
	case err := <-done:
		t.Log("returned", err)
	case <-time.After(5 * time.Second):
		t.Fatal("raw TransactWriteItems deadlocks")
	}
}
