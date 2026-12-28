package aks

import (
	"context"
	"testing"

	"github.com/stackshy/cloudemu/v2/services/aks/driver"
)

func TestProbeAADProfileIsCopy(t *testing.T) {
	ctx := context.Background()
	m := newTestMock()
	c := putAADCluster(t, m, func(in *driver.ClusterInput) {
		in.AADProfile = &driver.AADProfile{Managed: true, TenantID: "t1", AdminGroupObjectIDs: []string{"g1"}}
	})
	c.AADProfile.TenantID = "changed"
	got, _ := m.GetCluster(ctx, "rg-1", "c1")
	if got.AADProfile.TenantID != "t1" {
		t.Errorf("create result aliases the store: %s", got.AADProfile.TenantID)
	}
	got.AADProfile.AdminGroupObjectIDs[0] = "evil"
	again, _ := m.GetCluster(ctx, "rg-1", "c1")
	if again.AADProfile.AdminGroupObjectIDs[0] != "g1" {
		t.Errorf("get result aliases the store: %v", again.AADProfile.AdminGroupObjectIDs)
	}
}
