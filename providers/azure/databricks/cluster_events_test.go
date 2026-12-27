package databricks

import (
	"context"
	"slices"
	"testing"

	"github.com/stackshy/cloudemu/v2/services/databricks/driver"
)

func TestClusterEventsAndAutotermination(t *testing.T) {
	ctx := context.Background()
	m := newTestMock()

	cfg := driver.ClusterConfig{Name: "c", SparkVersion: "15.4.x-scala2.12", NodeTypeID: "Standard_DS3_v2", AutoterminationMinutes: 20}
	c, err := m.CreateCluster(ctx, cfg)
	requireNoError(t, err)
	assertEqual(t, int32(20), c.AutoterminationMinutes)

	cfg.AutoterminationMinutes = 30

	requireNoError(t, m.EditCluster(ctx, c.ID, cfg))
	requireNoError(t, m.PinCluster(ctx, c.ID))
	requireNoError(t, m.UnpinCluster(ctx, c.ID))
	requireNoError(t, m.ResizeCluster(ctx, c.ID, 2, 0, 0))
	requireNoError(t, m.DeleteCluster(ctx, c.ID))
	requireNoError(t, m.StartCluster(ctx, c.ID))
	requireNoError(t, m.RestartCluster(ctx, c.ID))

	got, err := m.GetCluster(ctx, c.ID)
	requireNoError(t, err)
	assertEqual(t, int32(30), got.AutoterminationMinutes)

	var types []string
	for _, e := range got.Events {
		types = append(types, e.Type)
	}

	want := []string{
		"CREATING", "RUNNING", "EDITED", "PINNED", "UNPINNED", "RESIZING", "TERMINATING", "STARTING", "RUNNING", "RESTARTING", "RUNNING",
	}
	if !slices.Equal(types, want) {
		t.Errorf("events %v, want %v", types, want)
	}
}
