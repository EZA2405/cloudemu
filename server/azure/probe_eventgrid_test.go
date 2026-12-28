package azure_test

import (
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/stackshy/cloudemu/v2"
	"github.com/stackshy/cloudemu/v2/config"
	"github.com/stackshy/cloudemu/v2/features/chaos"
	azureserver "github.com/stackshy/cloudemu/v2/server/azure"
)

func TestProbeEventGridOutage(t *testing.T) {
	eng := chaos.New(config.RealClock{})
	p := cloudemu.NewAzure(config.WithInterceptors(eng), config.WithAzureSubscriptions("00000000-0000-0000-0000-000000000000"))
	ts := httptest.NewServer(azureserver.New(azureserver.DriversFrom(p)))
	defer ts.Close()
	rg := ts.URL + "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg"
	do := func(m, u, b string) int {
		r, _ := http.NewRequest(m, u, strings.NewReader(b))
		r.Header.Set("Content-Type", "application/json")
		resp, err := http.DefaultClient.Do(r)
		if err != nil {
			t.Fatal(err)
		}
		resp.Body.Close()
		return resp.StatusCode
	}
	do("PUT", rg+"?api-version=2021-04-01", `{"location":"eastus"}`)
	ns := rg + "/providers/Microsoft.EventGrid/namespaces/n1?api-version=2025-02-15"
	top := rg + "/providers/Microsoft.EventGrid/topics/t1?api-version=2025-02-15"
	t.Log("create", do("PUT", ns, `{"location":"eastus"}`), do("PUT", top, `{"location":"eastus"}`))
	eng.Apply(chaos.ServiceOutage("eventbus", time.Hour))
	t.Log("during outage: delete topic", do("DELETE", top, ""), "delete namespace", do("DELETE", ns, ""))
}
