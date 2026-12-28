package azure_test

import (
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/stackshy/cloudemu/v2"
	"github.com/stackshy/cloudemu/v2/config"
	azureserver "github.com/stackshy/cloudemu/v2/server/azure"
)

func TestProbeWire(t *testing.T) {
	ts := httptest.NewServer(azureserver.New(azureserver.DriversFrom(cloudemu.NewAzure(config.WithAzureSubscriptions("00000000-0000-0000-0000-000000000000")))))
	defer ts.Close()
	sub := "/subscriptions/00000000-0000-0000-0000-000000000000"
	do := func(m, p, b string) {
		r, _ := http.NewRequest(m, ts.URL+p, strings.NewReader(b))
		r.Header.Set("Content-Type", "application/json")
		resp, err := http.DefaultClient.Do(r)
		if err != nil {
			t.Fatal(err)
		}
		d, _ := io.ReadAll(resp.Body)
		resp.Body.Close()
		if len(d) > 300 {
			d = d[:300]
		}
		t.Logf("%s %s -> %d %s", m, p, resp.StatusCode, d)
	}
	rg := sub + "/resourceGroups/rg"
	do("PUT", rg+"?api-version=2021-04-01", `{"location":"eastus"}`)
	do("PUT", sub+"/resourceGroups/rg2?api-version=2021-04-01", `{"location":"eastus"}`)
	do("POST", rg+"/moveResources?api-version=2023-12-01", `{"resources":[],"targetResourceGroup":"`+sub+`/resourceGroups/rg2"}`)
	do("POST", rg+"/validateMoveResources?api-version=2023-12-01", `{"resources":[],"targetResourceGroup":"`+sub+`/resourceGroups/rg2"}`)
	ws := rg + "/providers/Microsoft.Synapse/workspaces/ws"
	do("PUT", ws+"?api-version=2021-06-01", `{"location":"eastus","properties":{}}`)
	f := "/firewallRules/"
	do("PUT", ws+f+"Office?api-version=2021-06-01", `{"properties":{"startIpAddress":"10.0.0.1","endIpAddress":"10.0.0.9"}}`)
	do("PUT", ws+f+"any?api-version=2021-06-01", `{"properties":{"startIpAddress":"0.0.0.0","endIpAddress":"0.0.0.0"}}`)
	do("POST", ws+"/replaceAllIpFirewallRules?api-version=2021-06-01", `{"ipFirewallRules":{"OFFICE":{"startIpAddress":"10.0.0.1","endIpAddress":"10.0.0.2"}}}`)
	do("GET", ws+"/firewallRules?api-version=2021-06-01", ``)
	do("POST", ws+"/replaceAllIpFirewallRules?api-version=2021-06-01", `{}`)
	do("GET", ws+"/firewallRules?api-version=2021-06-01", ``)
	do("DELETE", ws+f+"office?api-version=2021-06-01", ``)
	do("GET", ws+f+"office?api-version=2021-06-01", ``)
	do("PUT", rg+"/providers/Microsoft.Synapse/workspaces/none"+f+"a?api-version=2021-06-01", `{"properties":{"startIpAddress":"10.0.0.1","endIpAddress":"10.0.0.9"}}`)
}
