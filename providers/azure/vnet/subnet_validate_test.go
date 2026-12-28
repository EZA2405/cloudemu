package vnet

import (
	"context"
	"testing"

	"github.com/stretchr/testify/require"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/services/networking/driver"
	"github.com/stackshy/cloudemu/v2/services/scope"
)

// TestDeleteInUse checks that a resource another one uses cannot be deleted
// alone, while its whole resource group can.
func TestDeleteInUse(t *testing.T) {
	ctx := context.Background()
	m := newTestMock()
	id := func(kind, name string) string { return m.resourceID(ctx, "rg", kind, name) }

	vnet, err := m.CreateVPC(ctx, driver.VPCConfig{CIDRBlock: "10.0.0.0/16", Tags: map[string]string{
		armVNetNameTag: "vn", armVNetRGTag: "rg",
	}})
	require.NoError(t, err)

	nsg, err := m.CreateSecurityGroup(ctx, driver.SecurityGroupConfig{Name: "nsg", VPCID: vnet.ID, Tags: map[string]string{
		tagNSGName: "nsg", tagNSGGroup: "rg",
	}})
	require.NoError(t, err)

	table, err := m.CreateRouteTable(ctx, driver.RouteTableConfig{VPCID: vnet.ID, Tags: map[string]string{
		armRouteTableNameTag: "rt", tagRouteTableGroup: "rg",
	}})
	require.NoError(t, err)

	address, err := m.AllocateAddress(ctx, driver.ElasticIPConfig{Tags: map[string]string{tagPublicIPName: "pip", tagPublicIPGroup: "rg"}})
	require.NoError(t, err)

	subnet, err := m.CreateSubnet(ctx, driver.SubnetConfig{VPCID: vnet.ID, CIDRBlock: "10.0.1.0/24", Tags: map[string]string{
		armSubnetNameTag: "s", armSubnetRouteTableTag: id("routeTables", "rt"), armSubnetNATTag: id("natGateways", "nat"),
	}})
	require.NoError(t, err)

	gateway, err := m.CreateNATGateway(ctx, driver.NATGatewayConfig{SubnetID: subnet.ID, Tags: map[string]string{
		tagNATGatewayName: "nat", tagNATGatewayGroup: "rg",
	}})
	require.NoError(t, err)

	_, err = m.CreateOrUpdateNetworkInterface(ctx, "rg", "nic", driver.AzureNICConfig{
		NetworkSecurityGroupID: id("networkSecurityGroups", "nsg"),
		IPConfigs: []driver.AzureIPConfig{{
			Name: "ipc", SubnetID: id("virtualNetworks", "vn") + "/subnets/s", PublicIPID: id("publicIPAddresses", "pip"),
		}},
	})
	require.NoError(t, err)

	for name, c := range map[string]struct {
		err  error
		code string
	}{
		"network":     {m.DeleteVPC(ctx, vnet.ID), driver.AzureCodeInUseSubnetCannotBeDeleted},
		"subnet":      {m.DeleteSubnet(ctx, subnet.ID), driver.AzureCodeInUseSubnetCannotBeDeleted},
		"group":       {m.DeleteSecurityGroup(ctx, nsg.ID), driver.AzureCodeInUseNetworkSecurityGroupCannotBeDeleted},
		"route table": {m.DeleteRouteTable(ctx, table.ID), driver.AzureCodeInUseRouteTableCannotBeDeleted},
		"gateway":     {m.DeleteNATGateway(ctx, gateway.ID), driver.AzureCodeInUseNatGatewayCannotBeDeleted},
		"address":     {m.ReleaseAddress(ctx, address.AllocationID), driver.AzureCodePublicIPAddressCannotBeDeleted},
	} {
		if got := cerrors.ReasonOf(c.err); got != c.code {
			t.Errorf("deleting the %s: reason %q, want %q (%v)", name, got, c.code, c.err)
		}
	}

	require.NoError(t, m.Purge(ctx, scope.Scope{ResourceGroup: "rg"}))

	if left, _ := m.DescribeSecurityGroups(ctx, []string{nsg.ID}); len(left) != 0 {
		t.Error("the network security group outlived its resource group")
	}
}
