package blobstorage

import (
	"context"
	"fmt"
	"sync"
	"testing"
	"time"

	"github.com/stackshy/cloudemu/v2/config"
	"github.com/stackshy/cloudemu/v2/internal/enginetest"
	"github.com/stackshy/cloudemu/v2/services/storage/driver"
)

type hookClock struct {
	config.RealClock
	hook func()
}

func (c *hookClock) Now() time.Time {
	if h := c.hook; h != nil {
		c.hook = nil
		h()
	}
	return c.RealClock.Now()
}

type hookEngine struct {
	*enginetest.Storage
	onCopy func()
}

func (e *hookEngine) Copy(ctx context.Context, dst, src config.StorageRef) error {
	if h := e.onCopy; h != nil {
		e.onCopy = nil
		h()
	}
	return e.Storage.Copy(ctx, dst, src)
}

func probeMock(t *testing.T) (*Mock, *hookClock, *hookEngine) {
	t.Helper()
	clk := &hookClock{}
	eng := &hookEngine{Storage: (&enginetest.Recorder{}).Storage()}
	m := New(config.NewOptions(config.WithStorageEngine(eng), config.WithClock(clk)))
	if _, err := m.CreateStorageAccount(t.Context(), driver.StorageAccountRef{Name: "one", ResourceGroup: "rg"}); err != nil {
		t.Fatal(err)
	}
	if err := m.CreateBucket(t.Context(), "one/files"); err != nil {
		t.Fatal(err)
	}
	return m, clk, eng
}

func probePut(t *testing.T, m *Mock, body string) {
	t.Helper()
	if err := m.PutObject(context.Background(), "one/files", "a", []byte(body), "text/plain", nil); err != nil {
		t.Error(err)
	}
}

// An overwrite between the read of the blob and the store of its snapshot.
func TestProbeSnapshotDuringOverwrite(t *testing.T) {
	m, clk, _ := probeMock(t)
	probePut(t, m, "old")
	clk.hook = func() { probePut(t, m, "new") }
	id, _, err := m.CreateBlobSnapshot(t.Context(), "one/files", "a")
	if err != nil {
		t.Fatal(err)
	}
	obj, err := m.GetBlobSnapshot(t.Context(), "one/files", "a", id)
	if err != nil {
		t.Fatalf("snapshot %s was created and cannot be read: %v", id, err)
	}
	t.Logf("snapshot = %q", obj.Data)
}

func TestProbeCopyDuringOverwrite(t *testing.T) {
	m, _, eng := probeMock(t)
	probePut(t, m, "old")
	eng.onCopy = func() { probePut(t, m, "new") }
	if err := m.CopyObject(t.Context(), "one/files", "b", driver.CopySource{Bucket: "one/files", Key: "a"}); err != nil {
		t.Fatalf("copy of a blob that always existed: %v", err)
	}
}

// Overwrites of one blob at the same time, then a delete: no bytes may stay.
func TestProbeConcurrentOverwriteLeaves(t *testing.T) {
	m, _, eng := probeMock(t)
	for i := range 300 {
		var wg sync.WaitGroup
		for j := range 8 {
			wg.Go(func() { probePut(t, m, fmt.Sprint(i, j)) })
		}
		wg.Wait()
	}
	if err := m.DeleteObject(t.Context(), "one/files", "a"); err != nil {
		t.Fatal(err)
	}
	if n := len(eng.Refs()); n != 0 {
		t.Errorf("%d bodies stay in the engine after the blob is deleted", n)
	}
}

// Overwrites and snapshots with plain goroutines, no hook.
func TestProbeSnapshotRace(t *testing.T) {
	m, _, _ := probeMock(t)
	probePut(t, m, "x")
	var ids []string
	done := make(chan struct{})
	go func() {
		defer close(done)
		for i := range 20000 {
			probePut(t, m, fmt.Sprint(i))
		}
	}()
	for range 3000 {
		id, _, err := m.CreateBlobSnapshot(context.Background(), "one/files", "a")
		if err == nil {
			ids = append(ids, id)
		}
	}
	<-done
	lost := 0
	for _, id := range ids {
		if _, err := m.GetBlobSnapshot(t.Context(), "one/files", "a", id); err != nil {
			lost++
		}
	}
	if lost > 0 {
		t.Errorf("%d of %d snapshots lost their bytes", lost, len(ids))
	}
}
