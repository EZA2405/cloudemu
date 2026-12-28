package serverkit

import (
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/stackshy/cloudemu/v2/config"
)

func probeDo(t *testing.T, c *http.Client, method, u, body string) (int, string) {
	t.Helper()
	req, err := http.NewRequestWithContext(t.Context(), method, u, strings.NewReader(body))
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer x")
	resp, err := c.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(resp.Body)
	return resp.StatusCode, string(b)
}

func short(s string) string {
	if len(s) > 300 {
		return s[:300]
	}
	return s
}

func roundTrip(t *testing.T, srv *httptest.Server, step string) {
	t.Helper()
	code, answer := postAdmin(t, srv, "snapshot", bundled(t, mustExport(t, srv)))
	t.Logf("%s: restore %d", step, code)
	if code != http.StatusOK {
		t.Errorf("%s: restore of an untouched export = %d %s", step, code, answer)
	}
}

func TestProbeAzureGroupDelete(t *testing.T) {
	const sub = "00000000-0000-0000-0000-000000000000"
	app := newTestApp(t, Config{Providers: []string{"azure"}, Host: "127.0.0.1", Ports: map[string]string{"azure": "0"}, Admin: true,
		AzureSubscriptions: []string{sub}})
	srv := httptest.NewTLSServer(app.handlerFor(app.backends["azure"], nil))
	t.Cleanup(srv.Close)
	c := srv.Client()
	rg := srv.URL + "/subscriptions/" + sub + "/resourceGroups/prg"
	mk := func(what, path, api, body string) {
		code, out := probeDo(t, c, "PUT", rg+path+"?api-version="+api, body)
		t.Logf("%s = %d %s", what, code, short(out))
	}
	mk("rg", "", "2022-09-01", `{"location":"eastus"}`)
	mk("kv", "/providers/Microsoft.KeyVault/vaults/probekv1", "2023-07-01", `{"location":"eastus","properties":{"tenantId":"`+sub+`","sku":{"family":"A","name":"standard"},"accessPolicies":[],"enableSoftDelete":true}}`)
	mk("st", "/providers/Microsoft.Storage/storageAccounts/probest1", "2023-01-01", `{"location":"eastus","sku":{"name":"Standard_LRS"},"kind":"StorageV2"}`)
	mk("ai", "/providers/Microsoft.CognitiveServices/accounts/probeai", "2023-05-01", `{"location":"eastus","sku":{"name":"S0"},"kind":"OpenAI","properties":{}}`)
	mk("la", "/providers/Microsoft.OperationalInsights/workspaces/probela", "2022-10-01", `{"location":"eastus","properties":{"sku":{"name":"PerGB2018"}}}`)
	mk("rsv", "/providers/Microsoft.RecoveryServices/vaults/probersv", "2023-04-01", `{"location":"eastus","sku":{"name":"Standard"},"properties":{}}`)
	mk("apim", "/providers/Microsoft.ApiManagement/service/probeapim", "2022-08-01", `{"location":"eastus","sku":{"name":"Developer","capacity":1},"properties":{"publisherEmail":"a@b.c","publisherName":"x"}}`)
	mk("appcs", "/providers/Microsoft.AppConfiguration/configurationStores/probeac", "2023-03-01", `{"location":"eastus","sku":{"name":"standard"}}`)
	mk("aks", "/providers/Microsoft.ContainerService/managedClusters/probeaks", "2024-02-01", `{"location":"eastus","identity":{"type":"SystemAssigned"},"properties":{"dnsPrefix":"p","agentPoolProfiles":[{"name":"np1","count":1,"vmSize":"Standard_DS2_v2","mode":"System"}]}}`)
	mk("vnet", "/providers/Microsoft.Network/virtualNetworks/probevnet", "2023-09-01", `{"location":"eastus","properties":{"addressSpace":{"addressPrefixes":["10.0.0.0/16"]}}}`)
	mk("deploy", "/providers/Microsoft.Resources/deployments/probedep", "2022-09-01", `{"properties":{"mode":"Incremental","template":{"$schema":"https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#","contentVersion":"1.0.0.0","resources":[]}}}`)
	roundTrip(t, srv, "before delete")
	code, out := probeDo(t, c, "DELETE", rg+"?api-version=2022-09-01", "")
	t.Logf("delete = %d %s", code, short(out))
	for range 100 {
		if code, _ = probeDo(t, c, "GET", rg+"?api-version=2022-09-01", ""); code == 404 {
			break
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Logf("get after delete = %d", code)
	code, out = probeDo(t, c, "GET", srv.URL+"/subscriptions/"+sub+"/providers/Microsoft.KeyVault/deletedVaults?api-version=2023-07-01", "")
	t.Logf("deleted vaults = %d %s", code, short(out))
	roundTrip(t, srv, "after delete")
}

func TestProbeGCPLeases(t *testing.T) {
	app := newTestApp(t, Config{Providers: []string{"gcp"}, BaseOptions: []config.Option{config.WithGCPProjects("test-project")}, Host: "127.0.0.1", Ports: map[string]string{"gcp": "0"}, Admin: true})
	srv := httptest.NewServer(app.handlerFor(app.backends["gcp"], nil))
	t.Cleanup(srv.Close)
	c := srv.Client()
	p := srv.URL + "/compute/v1/projects/test-project"
	do := func(what, m, path, body string) {
		code, out := probeDo(t, c, m, p+path, body)
		t.Logf("%s = %d %s", what, code, short(out))
	}
	do("net", "POST", "/global/networks", `{"name":"n1","autoCreateSubnetworks":false}`)
	do("subnet", "POST", "/regions/us-central1/subnetworks", `{"name":"s1","network":"projects/test-project/global/networks/n1","ipCidrRange":"10.1.0.0/24"}`)
	sn := "projects/test-project/regions/us-central1/subnetworks/s1"
	do("addr", "POST", "/regions/us-central1/addresses", `{"name":"a1","addressType":"INTERNAL","subnetwork":"`+sn+`","address":"10.1.0.10"}`)
	do("addr2", "POST", "/regions/us-central1/addresses", `{"name":"a2","addressType":"INTERNAL","subnetwork":"`+sn+`","address":"10.1.0.11","purpose":"SHARED_LOADBALANCER_VIP"}`)
	inst := func(n, ip string) {
		do(n, "POST", "/zones/us-central1-a/instances", `{"name":"`+n+`","machineType":"zones/us-central1-a/machineTypes/e2-micro","disks":[{"boot":true,"initializeParams":{"sourceImage":"projects/debian-cloud/global/images/family/debian-12"}}],"networkInterfaces":[{"subnetwork":"`+sn+`"`+ip+`}]}`)
	}
	inst("i1", `,"networkIP":"10.1.0.10"`)
	inst("i2", "")
	do("tpl", "POST", "/global/instanceTemplates", `{"name":"t1","properties":{"machineType":"e2-micro","disks":[{"boot":true,"initializeParams":{"sourceImage":"projects/debian-cloud/global/images/family/debian-12"}}],"networkInterfaces":[{"subnetwork":"`+sn+`"}]}}`)
	do("mig", "POST", "/zones/us-central1-a/instanceGroupManagers", `{"name":"m1","baseInstanceName":"m1","targetSize":2,"instanceTemplate":"projects/test-project/global/instanceTemplates/t1"}`)
	do("hc", "POST", "/regions/us-central1/healthChecks", `{"name":"h1","type":"TCP","tcpHealthCheck":{"port":80}}`)
	do("bs", "POST", "/regions/us-central1/backendServices", `{"name":"b1","loadBalancingScheme":"INTERNAL","protocol":"TCP","healthChecks":["projects/test-project/regions/us-central1/healthChecks/h1"]}`)
	fr := func(n, extra string) {
		do(n, "POST", "/regions/us-central1/forwardingRules", `{"name":"`+n+`","loadBalancingScheme":"INTERNAL","IPProtocol":"TCP","network":"projects/test-project/global/networks/n1","subnetwork":"`+sn+`","backendService":"projects/test-project/regions/us-central1/backendServices/b1"`+extra+`}`)
	}
	fr("f1", `,"ports":["80"]`)
	fr("f2", `,"ports":["81"],"IPAddress":"10.1.0.11"`)
	fr("f3", `,"ports":["82"],"IPAddress":"10.1.0.11"`)
	roundTrip(t, srv, "created")
	do("stop", "POST", "/zones/us-central1-a/instances/i1/stop", "")
	do("labels", "POST", "/regions/us-central1/forwardingRules/f1/setLabels", `{"labels":{"a":"b"},"labelFingerprint":""}`)
	do("resize", "POST", "/zones/us-central1-a/instanceGroupManagers/m1/resize?size=1", "")
	roundTrip(t, srv, "changed")
	do("del i2", "DELETE", "/zones/us-central1-a/instances/i2", "")
	do("del f2", "DELETE", "/regions/us-central1/forwardingRules/f2", "")
	do("del f1", "DELETE", "/regions/us-central1/forwardingRules/f1", "")
	do("del i1", "DELETE", "/zones/us-central1-a/instances/i1", "")
	do("del mig", "DELETE", "/zones/us-central1-a/instanceGroupManagers/m1", "")
	roundTrip(t, srv, "deleted")
	do("addrs", "GET", "/regions/us-central1/addresses/a1", "")
}

func TestProbeOpenShiftUsers(t *testing.T) {
	app := newTestApp(t, Config{Providers: []string{"aws"}, Host: "127.0.0.1", Ports: map[string]string{"aws": "0", "k8s": "0"}, Admin: true})
	srv := httptest.NewServer(app.handlerFor(app.backends["aws"], nil))
	t.Cleanup(srv.Close)
	c := srv.Client()
	base := srv.URL + "/api/clusters_mgmt/v1/clusters"
	do := func(what, m, path, body string) string {
		code, out := probeDo(t, c, m, base+path, body)
		t.Logf("%s = %d %s", what, code, short(out))
		return out
	}
	id := func(s string) string {
		_, rest, _ := strings.Cut(s, `"id":"`)
		v, _, _ := strings.Cut(rest, `"`)
		return v
	}
	cl := id(do("cluster", "POST", "", `{"name":"rosa1","region":{"id":"us-east-1"},"aws":{"sts":{"role_arn":"arn:aws:iam::123456789012:role/x"}},"version":{"id":"openshift-v4.15.0"}}`))
	a := id(do("idp a", "POST", "/"+cl+"/identity_providers", `{"name":"a","type":"HTPasswdIdentityProvider","htpasswd":{"users":{"items":[{"username":"alice","password":"Passw0rd-a"}]}}}`))
	do("idp b", "POST", "/"+cl+"/identity_providers", `{"name":"b","type":"HTPasswdIdentityProvider","htpasswd":{"username":"alice","password":"Passw0rd-b"}}`)
	do("import", "POST", "/"+cl+"/identity_providers/"+a+"/htpasswd_users/import", `{"items":[{"username":"carol","password":"Passw0rd-c"}]}`)
	do("patch idp", "PATCH", "/"+cl+"/identity_providers/"+a, `{"mapping_method":"add"}`)
	do("ldap", "POST", "/"+cl+"/identity_providers", `{"name":"l","type":"LDAPIdentityProvider","ldap":{"url":"ldap://x","bind_password":"secret"}}`)
	do("bad type", "POST", "/"+cl+"/identity_providers", `{"name":"q","type":"Nonsense"}`)
	cred := do("cred", "GET", "/"+cl+"/credentials", "")
	_, rest, _ := strings.Cut(cred, "/k8s/")
	uid := strings.FieldsFunc(rest, func(r rune) bool { return !(r >= '0' && r <= '9' || r >= 'a' && r <= 'z' || r == '-') })
	if len(uid) == 0 {
		t.Fatalf("no uid in %s", cred)
	}
	login := func(step, user, pass string) {
		tok, ok := app.k8s.Login(uid[0], user, pass)
		t.Logf("%s: login %s %s = %v, token user %q", step, user, pass, ok, app.k8s.OAuthTokenUser(uid[0], tok))
	}
	login("before", "alice", "Passw0rd-a")
	login("before", "alice", "Passw0rd-b")
	login("before", "alice", "nope")
	roundTrip(t, srv, "ocm")
	login("after", "alice", "Passw0rd-a")
	do("delete a", "DELETE", "/"+cl+"/identity_providers/"+a, "")
	login("deleted", "alice", "Passw0rd-a")
	login("deleted", "alice", "Passw0rd-b")
	do("list", "GET", "/"+cl+"/identity_providers", "")
}
