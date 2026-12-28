package clouddns

import (
	"net"
	"strings"

	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/services/dns/driver"
)

// checkPrivateConfig checks the settings only a private zone has. It has one
// of forwarding and peering, not both.
// https://cloud.google.com/dns/docs/reference/rest/v1/managedZones
func checkPrivateConfig(private bool, fwd *driver.ForwardingConfig, peer *driver.PeeringConfig) error {
	switch {
	case (fwd != nil || peer != nil) && !private:
		return cerrors.New(cerrors.InvalidArgument, "forwardingConfig and peeringConfig are only supported on private zones")
	case fwd != nil && peer != nil:
		return cerrors.New(cerrors.InvalidArgument, "forwardingConfig and peeringConfig cannot both be set on a zone")
	case fwd != nil:
		return checkForwarding(fwd)
	case peer != nil && peer.TargetNetworkURL == "":
		return cerrors.New(cerrors.InvalidArgument, "peeringConfig.targetNetwork.networkUrl is required")
	}

	return nil
}

func checkForwarding(fwd *driver.ForwardingConfig) error {
	if len(fwd.TargetNameServers) == 0 {
		return cerrors.New(cerrors.InvalidArgument, "forwardingConfig requires at least one targetNameServers entry")
	}

	for _, t := range fwd.TargetNameServers {
		ip := net.ParseIP(t.IPv4Address)
		if ip == nil || ip.To4() == nil || strings.Contains(t.IPv4Address, ":") {
			return cerrors.Newf(cerrors.InvalidArgument, "invalid forwarding target ipv4Address %q", t.IPv4Address)
		}

		if t.ForwardingPath != "" && t.ForwardingPath != "default" && t.ForwardingPath != "private" {
			return cerrors.New(cerrors.InvalidArgument, "forwardingPath must be one of default, private")
		}
	}

	return nil
}
