package vpc

import (
	"encoding/json"
	"testing"

	"github.com/stackshy/cloudemu/v2/services/networking/driver"
)

// A policy rule for traffic from the internet only, seen from another VM.
func TestProbePolicyNetworkContext(t *testing.T) {
	m := newTestMock()
	network, err := m.CreateVPC(t.Context(), driver.VPCConfig{CIDRBlock: "10.0.0.0/16", Tags: map[string]string{NetworkNameTag: "net"}})
	if err != nil {
		t.Fatal(err)
	}
	path := m.networkPathOf(network.ID)
	key, ok := parseRef(path)
	if !ok {
		t.Fatalf("network path %q", path)
	}
	for _, field := range []string{"srcNetworkContext", "srcNetworkType"} {
		pk := driver.GCPNetKey{Collection: ColFirewallPolicies, Project: key.Project, Scope: driver.GCPScopeGlobal, Name: "p-" + field[10:11]}
		body := `{"name":"` + pk.Name + `","associations":[{"name":"a","attachmentTarget":"` + path + `"}],"rules":[{"priority":10,"action":"allow","direction":"INGRESS",` +
			`"match":{"srcIpRanges":["0.0.0.0/0"],"` + field + `":"INTERNET","layer4Configs":[{"ipProtocol":"tcp","ports":["22"]}]}}]}`
		if err := m.PutGCPNetResource(t.Context(), pk, json.RawMessage(body)); err != nil {
			t.Logf("%s: put refused: %v", field, err)
			continue
		}
		layers, err := m.PacketRules(t.Context(), &driver.Attachment{VPCID: network.ID, PrivateIP: "10.0.0.2"})
		if err != nil {
			t.Fatal(err)
		}
		for _, l := range layers {
			for _, r := range l.Rules {
				if r.SourceID == pk.Name {
					t.Errorf("%s=INTERNET dropped: %s rule matches peers %+v", field, l.Name, r.Peers)
				}
			}
		}
		if err := m.DeleteGCPNetResource(t.Context(), pk); err != nil {
			t.Logf("delete: %v", err)
		}
	}
}
