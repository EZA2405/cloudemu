package gke

import (
	"context"
	"testing"

	"github.com/stackshy/cloudemu/v2/internal/lifecycle/lifecycletest"
)

func TestUnlockEffects(t *testing.T) {
	m := newTestMock()
	mon := &lifecycletest.Monitoring{}
	mon.Back = func(ctx context.Context) { _, _ = m.GetCluster(ctx, "us-central1", "prod") }
	m.SetMonitoring(mon)

	lifecycletest.Deferred(t, &mon.Reentrant, func(ctx context.Context) error {
		_, _, err := m.CreateCluster(ctx, &CreateClusterInput{Name: "prod", Location: "us-central1"})

		return err
	})
}
