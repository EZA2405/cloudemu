package oci

import (
	"encoding/json"
	"strings"
	"testing"

	"github.com/stackshy/cloudemu/v2/config"
	"github.com/stackshy/cloudemu/v2/internal/snapshot"
	computedriver "github.com/stackshy/cloudemu/v2/services/compute/driver"
	iamdriver "github.com/stackshy/cloudemu/v2/services/iam/driver"
	netdriver "github.com/stackshy/cloudemu/v2/services/networking/driver"
	"github.com/stackshy/cloudemu/v2/services/scope"
)

func TestProbeOldCompartmentState(t *testing.T) {
	p, ctx := New(), t.Context()
	c, err := p.Identity.CreateCompartment(ctx, iamdriver.OCICompartmentSpec{ParentID: config.DefaultTenancyOCID, Name: "net"})
	if err != nil {
		t.Fatal(err)
	}
	fz, err := p.Identity.Snapshot(ctx, snapshot.Options{})
	if err != nil {
		t.Fatal(err)
	}
	seg, err := snapshot.Encode(ctx, fz, nil)
	if err != nil {
		t.Fatal(err)
	}
	old := strings.ReplaceAll(string(seg.State), `"State":"ACTIVE",`, "")
	if old == string(seg.State) {
		t.Fatalf("setup: %s", old)
	}
	seg.State = json.RawMessage(old)
	q := New()
	if err := q.Identity.Restore(ctx, seg); err != nil {
		t.Logf("restore refuses: %v", err)
		return
	}
	st, ok := q.Identity.State(ctx, scope.Scope{Compartment: c.ID})
	t.Logf("state %q %v", st, ok)
	if st != scope.StateActive {
		t.Errorf("OLDSTATE compartment is %q after restore", st)
	}
	_, err = q.Identity.DeleteCompartment(ctx, c.ID)
	t.Logf("delete: %v", err)
}

func TestProbeCompartmentAfterTerminate(t *testing.T) {
	p, ctx := New(), t.Context()
	c, err := p.Identity.CreateCompartment(ctx, iamdriver.OCICompartmentSpec{ParentID: config.DefaultTenancyOCID, Name: "net"})
	if err != nil {
		t.Fatal(err)
	}
	in := scope.WithCompartment(ctx, c.ID)
	v, err := p.VCN.CreateVPC(in, netdriver.VPCConfig{CIDRBlock: "10.0.0.0/16"})
	if err != nil {
		t.Fatal(err)
	}
	s, err := p.VCN.CreateSubnet(in, netdriver.SubnetConfig{VPCID: v.ID, CIDRBlock: "10.0.1.0/24"})
	if err != nil {
		t.Fatal(err)
	}
	i, err := p.Compute.RunInstances(in, computedriver.InstanceConfig{ImageID: "ocid1.image.oc1..x", InstanceType: "VM.Standard.E4.Flex", SubnetID: s.ID}, 1)
	if err != nil {
		imgs, e2 := p.Compute.DescribeImages(ctx, nil)
		if e2 != nil || len(imgs) == 0 {
			t.Fatal(err, e2)
		}
		i, err = p.Compute.RunInstances(in, computedriver.InstanceConfig{ImageID: imgs[0].ID, InstanceType: "VM.Standard.E4.Flex", SubnetID: s.ID}, 1)
		if err != nil {
			t.Fatal(err)
		}
	}
	if err := p.Compute.TerminateInstances(in, []string{i[0].ID}); err != nil {
		t.Fatal(err)
	}
	if err := p.VCN.DeleteSubnet(in, s.ID); err != nil {
		t.Fatal(err)
	}
	if err := p.VCN.DeleteVPC(in, v.ID); err != nil {
		t.Fatal(err)
	}
	d, err := p.Identity.DeleteCompartment(ctx, c.ID)
	if err != nil || d.DeleteFailure != "" {
		t.Errorf("STUCK compartment: %+v %v", d, err)
	}
}
