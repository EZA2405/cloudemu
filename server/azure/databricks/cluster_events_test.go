package databricks_test

import (
	"slices"
	"testing"

	"github.com/databricks/databricks-sdk-go/service/compute"
)

// TestSDKClusterEvents reads the event log of a cluster, whose last PINNED or
// UNPINNED event is how the Terraform provider reads is_pinned, and the
// autotermination it was created with.
func TestSDKClusterEvents(t *testing.T) {
	ctx := t.Context()
	w := newWorkspace(t)

	wait, err := w.Clusters.Create(ctx, compute.CreateCluster{
		ClusterName: "c1", SparkVersion: "15.4.x-scala2.12", NodeTypeId: "Standard_DS3_v2", NumWorkers: 1, AutoterminationMinutes: 20,
	})
	if err != nil {
		t.Fatal(err)
	}

	got, err := w.Clusters.Get(ctx, compute.GetClusterRequest{ClusterId: wait.ClusterId})
	if err != nil {
		t.Fatal(err)
	}

	if got.AutoterminationMinutes != 20 {
		t.Errorf("autotermination_minutes = %d, want 20", got.AutoterminationMinutes)
	}

	if err := w.Clusters.PinByClusterId(ctx, wait.ClusterId); err != nil {
		t.Fatal(err)
	}

	if err := w.Clusters.UnpinByClusterId(ctx, wait.ClusterId); err != nil {
		t.Fatal(err)
	}

	list := func(req compute.GetEvents) []compute.EventType {
		t.Helper()

		req.ClusterId = wait.ClusterId

		var types []compute.EventType

		for events := w.Clusters.Events(ctx, req); events.HasNext(ctx); {
			e, err := events.Next(ctx)
			if err != nil {
				t.Fatal(err)
			}

			if e.ClusterId != wait.ClusterId || e.Timestamp == 0 {
				t.Errorf("event %+v has no cluster or time", e)
			}

			types = append(types, e.Type)
		}

		return types
	}

	newest := []compute.EventType{
		compute.EventTypeUnpinned, compute.EventTypePinned, compute.EventTypeRunning, compute.EventTypeCreating,
	}
	if types := list(compute.GetEvents{}); !slices.Equal(types, newest) {
		t.Errorf("events %v, want %v", types, newest)
	}

	pins := []compute.EventType{compute.EventTypePinned, compute.EventTypeUnpinned}
	if types := list(compute.GetEvents{EventTypes: pins, Order: compute.GetEventsOrderAsc, Limit: 1}); !slices.Equal(types, pins) {
		t.Errorf("pin events over two pages %v, want %v", types, pins)
	}

	if _, err := w.Clusters.EventsAll(ctx, compute.GetEvents{ClusterId: "missing"}); err == nil {
		t.Error("the events of a missing cluster were listed")
	}
}
