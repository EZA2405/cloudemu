package vcn

import (
	"context"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/services/networking/driver"
)

var _ driver.OCINetwork = (*Mock)(nil)

// getOne reads one resource through its listing and names its kind when there
// is none.
func getOne[T any](
	ctx context.Context, describe func(context.Context, []string) ([]T, error), kind, id string,
) (*T, error) {
	found, err := describe(ctx, []string{id})
	if err != nil {
		return nil, err
	}

	if len(found) == 0 {
		return nil, cerrors.Newf(cerrors.NotFound, "%s %s not found", kind, id)
	}

	return &found[0], nil
}

// GetVCN implements driver.OCINetwork.
func (m *Mock) GetVCN(ctx context.Context, id string) (*driver.VPCInfo, error) {
	return getOne(ctx, m.DescribeVPCs, "vcn", id)
}

// GetVCNSubnet implements driver.OCINetwork.
func (m *Mock) GetVCNSubnet(ctx context.Context, id string) (*driver.SubnetInfo, error) {
	return getOne(ctx, m.DescribeSubnets, "subnet", id)
}

// GetVCNRouteTable implements driver.OCINetwork.
func (m *Mock) GetVCNRouteTable(ctx context.Context, id string) (*driver.RouteTable, error) {
	return getOne(ctx, m.DescribeRouteTables, "routeTable", id)
}

// GetSecurityList implements driver.OCINetwork.
func (m *Mock) GetSecurityList(ctx context.Context, id string) (*driver.NetworkACL, error) {
	return getOne(ctx, m.DescribeNetworkACLs, "securityList", id)
}

// GetNSG implements driver.OCINetwork.
func (m *Mock) GetNSG(ctx context.Context, id string) (*driver.SecurityGroupInfo, error) {
	return getOne(ctx, m.DescribeSecurityGroups, "networkSecurityGroup", id)
}

// GetInternetGateway implements driver.OCINetwork.
func (m *Mock) GetInternetGateway(ctx context.Context, id string) (*driver.InternetGateway, error) {
	return getOne(ctx, m.DescribeInternetGateways, "internetGateway", id)
}

// GetNATGateway implements driver.OCINetwork.
func (m *Mock) GetNATGateway(ctx context.Context, id string) (*driver.NATGateway, error) {
	return getOne(ctx, m.DescribeNATGateways, "natGateway", id)
}

// GetServiceGateway implements driver.OCINetwork.
func (m *Mock) GetServiceGateway(ctx context.Context, id string) (*driver.VPCEndpoint, error) {
	return getOne(ctx, m.DescribeVPCEndpoints, "serviceGateway", id)
}

// GetLocalPeeringGateway implements driver.OCINetwork.
func (m *Mock) GetLocalPeeringGateway(ctx context.Context, id string) (*driver.OCILocalPeeringGateway, error) {
	return getOne(ctx, m.DescribeLocalPeeringGateways, "localPeeringGateway", id)
}

// GetDHCPOptions implements driver.OCINetwork.
func (m *Mock) GetDHCPOptions(ctx context.Context, id string) (*driver.OCIDHCPOptions, error) {
	return getOne(ctx, m.DescribeDHCPOptions, "dhcpOptions", id)
}

// GetPublicIP implements driver.OCINetwork.
func (m *Mock) GetPublicIP(ctx context.Context, id string) (*driver.ElasticIP, error) {
	return getOne(ctx, m.DescribeAddresses, "publicIp", id)
}

// GetPrivateIP implements driver.OCINetwork.
func (m *Mock) GetPrivateIP(ctx context.Context, id string) (*driver.OCIPrivateIP, error) {
	return getOne(ctx, m.DescribePrivateIPs, "privateIp", id)
}

// GetVNIC implements driver.OCINetwork.
func (m *Mock) GetVNIC(ctx context.Context, id string) (*driver.OCIVNIC, error) {
	return getOne(ctx, m.DescribeVNICs, "vnic", id)
}
