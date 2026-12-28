package azure

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"

	"github.com/Azure/azure-sdk-for-go/sdk/azcore/policy"
	"github.com/Azure/azure-sdk-for-go/sdk/data/azcosmos"
	"github.com/Azure/azure-sdk-for-go/sdk/data/aztables"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/blob"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/blockblob"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/container"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/sas"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azqueue"
	qsas "github.com/Azure/azure-sdk-for-go/sdk/storage/azqueue/sas"

	"github.com/stackshy/cloudemu/v2/config"
	"github.com/stackshy/cloudemu/v2/internal/sdkconfig"
	"github.com/stackshy/cloudemu/v2/server/wire/azurestorage"
	storagedriver "github.com/stackshy/cloudemu/v2/services/storage/driver"
)

const pSub = "/subscriptions/00000000-0000-0000-0000-000000000000"

func (e *storageAuthEnv) raw(t *testing.T, method, u, body string, hdr map[string]string) (int, string) {
	t.Helper()
	if strings.HasPrefix(u, "/") {
		u = e.srv.URL + u
	}
	req, err := http.NewRequestWithContext(context.Background(), method, u, strings.NewReader(body))
	if err != nil {
		t.Fatal(err)
	}
	for k, v := range hdr {
		if k == "Host" {
			req.Host = v
			continue
		}
		req.Header.Set(k, v)
	}
	resp, err := e.srv.Client().Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(resp.Body)
	return resp.StatusCode, resp.Header.Get("X-Ms-Error-Code") + " " + string(b)
}

func (e *storageAuthEnv) tok(t *testing.T, aud string) string {
	return "Bearer " + jwtWith(t, map[string]any{"aud": aud, "oid": "o1", "exp": float64(time.Now().Add(time.Hour).Unix())})
}

func (e *storageAuthEnv) arm(t *testing.T, method, path, ver, body string) string {
	t.Helper()
	st, out := e.raw(t, method, pSub+path+"?api-version="+ver, body, map[string]string{
		"Authorization": e.tok(t, "https://management.azure.com"), "Content-Type": "application/json"})
	if st >= 300 {
		t.Logf("ARM %s %s: %d %.300s", method, path, st, out)
	}
	return strings.TrimSpace(out)
}

func cut(s string) string {
	if len(s) > 160 {
		s = s[:160]
	}
	return strings.ReplaceAll(s, "\n", " ")
}

func svcSAS(svc azurestorage.Service, key, acct, res string, f azurestorage.SASFields) url.Values {
	f.CanonicalizedStorage = azurestorage.CanonicalizedResource(svc, acct, res)
	return azurestorage.NewServiceSAS(svc, key, &f)
}

func soon() string { return time.Now().Add(time.Hour).UTC().Format("2006-01-02T15:04:05Z") }

func seedProbe(t *testing.T) (*storageAuthEnv, *azblob.Client) {
	e := newStorageAuthEnv(t, true, config.RealClock{})
	c := e.blobs(t, e.key)
	ctx := context.Background()
	if _, err := e.cloud.Subscriptions.CreateSubscription(ctx, "00000000-0000-0000-0000-000000000000"); err != nil {
		t.Logf("sub: %v", err)
	}
	if _, err := c.CreateContainer(ctx, "ctr", nil); err != nil {
		t.Fatal(err)
	}
	if _, err := c.UploadBuffer(ctx, "ctr", "blob", []byte("data"), nil); err != nil {
		t.Fatal(err)
	}
	return e, c
}

func TestProbeBlob(t *testing.T) {
	ctx := context.Background()
	e, c := seedProbe(t)

	// cross-account copy
	other, _ := e.cloud.BlobStorage.CreateStorageAccount(ctx, storagedriver.StorageAccountRef{Name: "victimacct"})
	_ = other
	k := storagedriver.AzureContainerKey("victimacct", "priv")
	if err := e.cloud.BlobStorage.CreateBucket(ctx, k); err != nil {
		t.Fatal(err)
	}
	if err := e.cloud.BlobStorage.PutObject(ctx, k, "secret", []byte("top"), "text/plain", nil); err != nil {
		t.Fatal(err)
	}
	dst := c.ServiceClient().NewContainerClient("ctr").NewBlobClient("stolen")
	_, err := dst.StartCopyFromURL(ctx, e.srv.URL+"/victimacct/priv/secret", nil)
	b := make([]byte, 10)
	n, derr := c.DownloadBuffer(ctx, "ctr", "stolen", b, nil)
	t.Logf("COPY other account, no source credential: err=%v got=%q derr=%v", err, b[:max(n, 0)], derr)

	// a container SAS (write) of ctr copying from another container
	if _, err := c.CreateContainer(ctx, "ctr2", nil); err != nil {
		t.Fatal(err)
	}
	_, _ = c.UploadBuffer(ctx, "ctr2", "s2", []byte("s2"), nil)
	w := svcSAS("b", e.key, storageTestAccount, "ctr", azurestorage.SASFields{Resource: "c", Permission: "rcw", Expiry: soon()})
	st, out := e.call(t, "PUT", "ctr/st2?"+w.Encode(), "", map[string]string{"X-Ms-Copy-Source": e.srv.URL + "/" + storageTestAccount + "/ctr2/s2"})
	st3, out3 := e.raw(t, "GET", e.url()+"ctr/st2?"+w.Encode(), "", nil)
	t.Logf("COPY with a SAS for ctr from private ctr2: %d %s; read %d %s", st, out, st3, cut(out3))

	noexp := svcSAS("b", e.key, storageTestAccount, "ctr", azurestorage.SASFields{Resource: "c", Permission: "r"})
	st, out = e.call(t, "GET", "ctr/blob?"+noexp.Encode(), "", nil)
	t.Logf("SAS without se: %d %s", st, out)
	badexp := svcSAS("b", e.key, storageTestAccount, "ctr", azurestorage.SASFields{Resource: "c", Permission: "r", Expiry: "2020-01-01 00:00"})
	st, out = e.call(t, "GET", "ctr/blob?"+badexp.Encode(), "", nil)
	t.Logf("SAS with unreadable se: %d %s", st, out)
	ip := svcSAS("b", e.key, storageTestAccount, "ctr", azurestorage.SASFields{Resource: "c", Permission: "r", Expiry: soon(), IP: "203.0.113.9"})
	st, out = e.call(t, "GET", "ctr/blob?"+ip.Encode(), "", nil)
	t.Logf("SAS with sip of another host: %d %s", st, out)
	cr := svcSAS("b", e.key, storageTestAccount, "ctr", azurestorage.SASFields{Resource: "c", Permission: "c", Expiry: soon()})
	st, out = e.call(t, "PUT", "ctr/blob?"+cr.Encode(), "x", map[string]string{"X-Ms-Blob-Type": "BlockBlob"})
	t.Logf("SAS sp=c overwrites an existing blob: %d %s", st, out)
	tg := svcSAS("b", e.key, storageTestAccount, "ctr", azurestorage.SASFields{Resource: "c", Permission: "t", Expiry: soon()})
	st, out = e.call(t, "GET", "ctr/blob?comp=tags&"+tg.Encode(), "", nil)
	t.Logf("SAS sp=t reads tags: %d %s", st, out)
	acl := azurestorage.NewAccountSAS(storageTestAccount, e.key, &azurestorage.SASFields{Services: "b", ResourceTypes: "sco", Permission: "rwdlac", Expiry: soon()})
	st, out = e.call(t, "PUT", "ctr2?restype=container&comp=acl&"+acl.Encode(), "", map[string]string{"X-Ms-Blob-Public-Access": "container"})
	st2, out2 := e.call(t, "GET", "ctr2/s2", "", nil)
	t.Logf("account SAS makes container public: %d %s; anonymous read %d %s", st, out, st2, out2)
	st, out = e.raw(t, "GET", e.url()+"ctr2?restype=container&comp=acl", "", nil)
	t.Logf("anonymous reads ACL of public container: %d %s", st, cut(out))

	// attributes
	key := map[string]string{}
	_ = key
	base := "/resourceGroups/rg-p/providers/Microsoft.Storage/storageAccounts/lockedacct"
	e.arm(t, "PUT", "/resourceGroups/rg-p", "2021-04-01", `{"location":"eastus"}`)
	e.arm(t, "PUT", base, "2023-05-01", `{"location":"eastus","kind":"StorageV2","sku":{"name":"Standard_LRS"},"properties":{"allowSharedKeyAccess":false,"allowBlobPublicAccess":false}}`)
	var ks struct{ Keys []struct{ Value string } }
	_ = json.Unmarshal([]byte(e.arm(t, "POST", base+"/listKeys", "2023-05-01", "")), &ks)
	if len(ks.Keys) > 0 {
		cred, _ := azblob.NewSharedKeyCredential("lockedacct", ks.Keys[0].Value)
		lc, _ := azblob.NewClientWithSharedKeyCredential(e.srv.URL+"/lockedacct/", cred, &azblob.ClientOptions{ClientOptions: sdkconfig.AzureClientOptions(e.srv.URL, e.srv.Client()).ClientOptions})
		pub := container.PublicAccessTypeContainer
		_, err := lc.CreateContainer(ctx, "pub", &azblob.CreateContainerOptions{Access: &pub})
		_, _ = lc.UploadBuffer(ctx, "pub", "b", []byte("x"), nil)
		st, out := e.raw(t, "GET", "/lockedacct/pub/b", "", nil)
		t.Logf("allowSharedKeyAccess=false, key create public container: err=%v; allowBlobPublicAccess=false anonymous read: %d %s", err, st, cut(out))
	}
}

func TestProbeBlobGood(t *testing.T) {
	ctx := context.Background()
	e, c := seedProbe(t)
	name := "a dir/ü+x&y=1 %41.txt"
	_, err := c.UploadBuffer(ctx, "ctr", name, []byte("data"), nil)
	t.Logf("GOOD upload special: %v", err)
	bc := c.ServiceClient().NewContainerClient("ctr").NewBlockBlobClient(name)
	u, err := bc.GetSASURL(sas.BlobPermissions{Read: true, Write: true, Create: true, Tag: true, Delete: true}, time.Now().Add(time.Hour), nil)
	t.Logf("GOOD sasurl: %v", err)
	opts := sdkconfig.AzureClientOptions(e.srv.URL, e.srv.Client()).ClientOptions
	sc, _ := blockblob.NewClientWithNoCredential(u, &blockblob.ClientOptions{ClientOptions: opts})
	_, err = sc.DownloadStream(ctx, nil)
	t.Logf("GOOD blob SAS download: %v", err)
	_, err = sc.UploadBuffer(ctx, make([]byte, 3<<20), &blockblob.UploadBufferOptions{BlockSize: 1 << 20})
	t.Logf("GOOD blob SAS staged upload: %v", err)
	_, err = sc.SetTags(ctx, map[string]string{"a": "b"}, nil)
	t.Logf("GOOD blob SAS rwt set tags: %v", err)
	snap, err := bc.CreateSnapshot(ctx, nil)
	t.Logf("GOOD snapshot: %v", err)
	if err == nil {
		s, _ := bc.WithSnapshot(*snap.Snapshot)
		su, err := s.GetSASURL(sas.BlobPermissions{Read: true}, time.Now().Add(time.Hour), nil)
		sn, _ := blob.NewClientWithNoCredential(su, &blob.ClientOptions{ClientOptions: opts})
		_, err2 := sn.DownloadStream(ctx, nil)
		t.Logf("GOOD snapshot SAS: %v %v", err, err2)
	}
	if err == nil {
		ts, _ := time.Parse(blob.SnapshotTimeFormat, *snap.Snapshot)
		cred, _ := azblob.NewSharedKeyCredential(storageTestAccount, e.key)
		qp, serr := sas.BlobSignatureValues{ContainerName: "ctr", BlobName: name, SnapshotTime: ts, ExpiryTime: time.Now().Add(time.Hour), Permissions: "r"}.SignWithSharedKey(cred)
		st, out := e.raw(t, "GET", e.url()+"ctr/"+url.PathEscape(name)+"?snapshot="+url.QueryEscape(*snap.Snapshot)+"&"+qp.Encode(), "", nil)
		t.Logf("GOOD snapshot SAS by hand sr=%s: %v %d %s", qp.Resource(), serr, st, cut(out))
	}
	vq := url.Values{"sv": {"2022-11-02"}, "sr": {"bv"}, "sp": {"r"}, "se": {soon()}, "versionid": {"2024-01-01T00:00:00.0000000Z"}}
	vq.Set("sig", azurestorage.Sign(e.key, strings.Join([]string{"r", "", vq.Get("se"), "/blob/" + storageTestAccount + "/ctr/blob", "", "", "", "2022-11-02", "bv", vq.Get("versionid"), "", "", "", "", "", ""}, "\n")))
	stv, outv := e.raw(t, "GET", e.url()+"ctr/blob?"+vq.Encode(), "", nil)
	t.Logf("GOOD version SAS sr=bv (404 or 200 ok, 403 bad): %d %s", stv, cut(outv))
	cu, err := c.ServiceClient().NewContainerClient("ctr").GetSASURL(sas.ContainerPermissions{Read: true, List: true}, time.Now().Add(time.Hour), nil)
	cc, _ := container.NewClientWithNoCredential(cu, &container.ClientOptions{ClientOptions: opts})
	_, err2 := cc.NewListBlobsHierarchyPager("/", &container.ListBlobsHierarchyOptions{Prefix: to("a dir/")}).NextPage(ctx)
	t.Logf("GOOD container SAS list: %v %v", err, err2)
	_, err = c.ServiceClient().GetProperties(ctx, nil)
	t.Logf("GOOD service props: %v", err)
	_, err = c.NewListContainersPager(&azblob.ListContainersOptions{Prefix: to("c"), Include: azblob.ListContainersInclude{Metadata: true}}).NextPage(ctx)
	t.Logf("GOOD list containers: %v", err)
	// default account
	keys, err := e.cloud.BlobStorage.ListStorageAccountKeys(ctx, storagedriver.AzureDefaultStorageAccount)
	t.Logf("default account keys: %d %v", len(keys), err)
	if err == nil {
		cred, _ := azblob.NewSharedKeyCredential(storagedriver.AzureDefaultStorageAccount, keys[0].Value)
		dc, _ := azblob.NewClientWithSharedKeyCredential(e.srv.URL+"/", cred, &azblob.ClientOptions{ClientOptions: opts})
		_, err = dc.CreateContainer(ctx, "defctr", nil)
		t.Logf("GOOD default account key: %v", err)
	}
	q, _ := azqueue.NewSharedKeyCredential(storageTestAccount, e.key)
	qs, _ := azqueue.NewServiceClientWithSharedKeyCredential(e.url(), q, &azqueue.ClientOptions{ClientOptions: opts})
	_, err = qs.CreateQueue(ctx, "queue1", nil)
	qu, err2 := qs.NewQueueClient("queue1").GetSASURL(qsas.QueuePermissions{Add: true, Process: true, Read: true, Update: true}, time.Now().Add(time.Hour), nil)
	qc, _ := azqueue.NewQueueClientWithNoCredential(qu, &azqueue.ClientOptions{ClientOptions: opts})
	_, err3 := qc.EnqueueMessage(ctx, "hi", nil)
	d, err4 := qc.DequeueMessage(ctx, nil)
	var err5 error
	if err4 == nil && len(d.Messages) > 0 {
		_, err5 = qc.DeleteMessage(ctx, *d.Messages[0].MessageID, *d.Messages[0].PopReceipt, nil)
	}
	t.Logf("GOOD queue SAS: %v %v %v %v %v", err, err2, err3, err4, err5)
}

func to(s string) *string { return &s }

func TestProbeTable(t *testing.T) {
	ctx := context.Background()
	e, _ := seedProbe(t)
	opts := sdkconfig.AzureClientOptions(e.srv.URL, e.srv.Client()).ClientOptions
	tc, _ := aztables.NewSharedKeyCredential(storageTestAccount, e.key)
	ts, _ := aztables.NewServiceClientWithSharedKey(e.url(), tc, &aztables.ClientOptions{ClientOptions: opts})
	_, err := ts.CreateTable(ctx, "MyTable", nil)
	cl := ts.NewClient("MyTable")
	_, err2 := cl.AddEntity(ctx, []byte(`{"PartitionKey":"p two's","RowKey":"ü/1","V":1}`), nil)
	_, err3 := cl.GetEntity(ctx, "p two's", "ü/1", nil)
	_, err4 := cl.AddEntity(ctx, []byte(`{"PartitionKey":"p","RowKey":"r","V":1}`), nil)
	_, err5 := cl.SubmitTransaction(ctx, []aztables.TransactionAction{{ActionType: aztables.TransactionTypeInsertMerge, Entity: []byte(`{"PartitionKey":"p","RowKey":"r2"}`)}}, nil)
	t.Logf("GOOD table: %v %v %v %v %v", err, err2, err3, err4, err5)

	tsas := func(sp string, extra map[string]string) url.Values {
		q := url.Values{"sv": {"2019-02-02"}, "tn": {"MyTable"}, "sp": {sp}, "se": {soon()}}
		for k, v := range extra {
			q.Set(k, v)
		}
		str := strings.Join([]string{q.Get("sp"), "", q.Get("se"), "/table/" + storageTestAccount + "/mytable", "", "", "", q.Get("sv"),
			q.Get("spk"), q.Get("srk"), q.Get("epk"), q.Get("erk")}, "\n")
		q.Set("sig", azurestorage.Sign(e.key, str))
		return q
	}
	rng := tsas("rd", map[string]string{"spk": "zzz", "epk": "zzz"})
	st, out := e.raw(t, "GET", e.url()+"MyTable(PartitionKey='p',RowKey='r')?"+rng.Encode(), "", map[string]string{"Accept": "application/json"})
	st2, out2 := e.raw(t, "GET", e.url()+"MyTable()?"+rng.Encode(), "", map[string]string{"Accept": "application/json"})
	t.Logf("table SAS only for partition zzz reads p: %d %s; query: %d %s", st, cut(out), st2, cut(out2))

	ro := tsas("r", nil)
	mk := func(line, enc string) string {
		return strings.ReplaceAll("--b\nContent-Type: multipart/mixed; boundary=c\n\n--c\nContent-Type: application/http\n"+
			"Content-Transfer-Encoding: "+enc+"\n\n"+line+" /"+storageTestAccount+"/MyTable(PartitionKey"+map[bool]string{true: "=3D", false: "="}[enc != "binary"]+"'p',RowKey"+
			map[bool]string{true: "=3D", false: "="}[enc != "binary"]+"'r') HTTP/1.1\nIf-Match: *\n\n\n--c--\n\n--b--\n", "\n", "\r\n")
	}
	mp := map[string]string{"Content-Type": "multipart/mixed; boundary=b", "Accept": "application/json"}
	st, out = e.raw(t, "POST", e.url()+"$batch?"+ro.Encode(), mk("DELETE", "binary"), mp)
	t.Logf("read SAS batch delete, plain: %d %s", st, cut(out))
	st, out = e.raw(t, "POST", e.url()+"$batch?"+ro.Encode(), mk("DELETE=\n", "quoted-printable"), mp)
	st2, out2 = e.raw(t, "GET", e.url()+"MyTable(PartitionKey='p',RowKey='r')?"+ro.Encode(), "", map[string]string{"Accept": "application/json"})
	t.Logf("read SAS batch delete, quoted-printable: %d %s; entity after: %d %s", st, cut(out), st2, cut(out2))

	up := tsas("au", nil)
	st, out = e.raw(t, "PUT", e.url()+"MyTable?comp=acl&"+up.Encode(), `<?xml version="1.0"?><SignedIdentifiers><SignedIdentifier><Id>own</Id><AccessPolicy><Start>2020-01-01T00:00:00Z</Start><Expiry>2040-01-01T00:00:00Z</Expiry><Permission>raud</Permission></AccessPolicy></SignedIdentifier></SignedIdentifiers>`, map[string]string{"User-Agent": "azsdk-go-aztables/v1.3.0"})
	t.Logf("table SAS sp=au sets the table ACL: %d %s", st, cut(out))
	st, out = e.raw(t, "GET", e.url()+"MyTable?comp=acl&"+ro.Encode(), "", map[string]string{"User-Agent": "azsdk-go-aztables/v1.3.0"})
	t.Logf("table SAS sp=r reads the table ACL: %d %s", st, cut(out))
}

func TestProbeCosmos(t *testing.T) {
	ctx := context.Background()
	e, _ := seedProbe(t)
	e.arm(t, "PUT", "/resourceGroups/rg-p", "2021-04-01", `{"location":"eastus"}`)
	base := "/resourceGroups/rg-p/providers/Microsoft.DocumentDB/databaseAccounts/pcosmos"
	e.arm(t, "PUT", base, "2024-05-15", `{"location":"eastus","properties":{"databaseAccountOfferType":"Standard","disableLocalAuth":true,"locations":[{"locationName":"eastus"}]}}`)
	var ks map[string]string
	_ = json.Unmarshal([]byte(e.arm(t, "POST", base+"/listKeys", "2024-05-15", "")), &ks)
	cred, err := azcosmos.NewKeyCredential(ks["primaryMasterKey"])
	if err != nil {
		t.Fatal(err)
	}
	co := azcosmos.ClientOptions{ClientOptions: sdkconfig.AzureClientOptions(e.srv.URL, e.srv.Client()).ClientOptions}
	co.Retry = policy.RetryOptions{MaxRetries: -1}
	c, err := azcosmos.NewClientWithKey(e.srv.URL+"/pcosmos/", cred, &co)
	if err != nil {
		t.Fatal(err)
	}
	_, err = c.CreateDatabase(ctx, azcosmos.DatabaseProperties{ID: "db"}, nil)
	db, _ := c.NewDatabase("db")
	_, err2 := db.CreateContainer(ctx, azcosmos.ContainerProperties{ID: "My Coll", PartitionKeyDefinition: azcosmos.PartitionKeyDefinition{Paths: []string{"/pk"}}}, nil)
	ct, _ := c.NewContainer("db", "My Coll")
	pk := azcosmos.NewPartitionKeyString("p")
	t.Logf("GOOD cosmos (disableLocalAuth=true, key should be refused by Azure): %v %v", err, err2)
	for _, id := range []string{"i1", "a b+c", "ü%41", "x=y&z"} {
		b, _ := json.Marshal(map[string]string{"id": id, "pk": "p"})
		_, e1 := ct.CreateItem(ctx, pk, b, nil)
		_, e2 := ct.ReadItem(ctx, pk, id, nil)
		t.Logf("GOOD cosmos id %q: %v | %v", id, e1, e2)
	}
	_, e3 := ct.NewQueryItemsPager("select * from c", pk, nil).NextPage(ctx)
	_, e4 := ct.ReadThroughput(ctx, nil)
	t.Logf("GOOD cosmos query: %v; offer %v", e3, e4)

	ro := ks["primaryReadonlyMasterKey"]
	do := func(method, typ, link, path, body string, hdr map[string]string) (int, string) {
		date := time.Now().UTC().Format(http.TimeFormat)
		raw, _ := base64.StdEncoding.DecodeString(ro)
		m := hmac.New(sha256.New, raw)
		m.Write([]byte(strings.ToLower(method) + "\n" + typ + "\n" + link + "\n" + strings.ToLower(date) + "\n\n"))
		h := map[string]string{"X-Ms-Date": date, "X-Ms-Version": "2018-12-31", "X-Ms-Documentdb-Partitionkey": `["p"]`,
			"Authorization": url.QueryEscape("type=master&ver=1.0&sig=" + base64.StdEncoding.EncodeToString(m.Sum(nil)))}
		for k, v := range hdr {
			h[k] = v
		}
		return e.raw(t, method, "/pcosmos"+path, body, h)
	}
	l := "dbs/db/colls/My Coll/docs"
	p := "/dbs/db/colls/My%20Coll/docs"
	st, out := do("DELETE", "docs", l+"/i1", p+"/i1", "", nil)
	t.Logf("read-only key DELETE: %d %s", st, cut(out))
	st, out = do("POST", "docs", "dbs/db/colls/My Coll", p, `{"id":"ro","pk":"p"}`, map[string]string{"X-Ms-Documentdb-Isquery": "False"})
	t.Logf("read-only key POST isquery=False: %d %s", st, cut(out))
	st, out = do("DELETE", "docs", l+"/i1", p+"/i1", "", map[string]string{"X-Ms-Documentdb-Isquery": "True"})
	_, e5 := ct.ReadItem(ctx, pk, "i1", nil)
	t.Logf("read-only key DELETE isquery=True: %d %s; item after: err=%v", st, cut(out), e5 != nil)
	st, out = do("DELETE", "dbs", "dbs/db", "/dbs/db", "", map[string]string{"Content-Type": "application/query+json"})
	t.Logf("read-only key DELETE database as query+json: %d %s", st, cut(out))
}

func TestProbeEventGridAndOthers(t *testing.T) {
	e, _ := seedProbe(t)
	e.arm(t, "PUT", "/resourceGroups/rg-p", "2021-04-01", `{"location":"eastus"}`)
	base := "/resourceGroups/rg-p/providers/Microsoft.EventGrid/topics/ptopic"
	e.arm(t, "PUT", base, "2022-06-15", `{"location":"eastus","properties":{"disableLocalAuth":true}}`)
	var ks map[string]string
	_ = json.Unmarshal([]byte(e.arm(t, "POST", base+"/listKeys", "2022-06-15", "")), &ks)
	host := "ptopic.eastus-1.eventgrid.azure.net"
	ev := `[{"id":"1","subject":"s","eventType":"t","eventTime":"2026-01-01T00:00:00Z","data":{},"dataVersion":"1"}]`
	pub := func(h map[string]string) (int, string) {
		h["Host"] = host
		h["Content-Type"] = "application/json"
		return e.raw(t, "POST", "/api/events?api-version=2018-01-01", ev, h)
	}
	sign := func(exp string) string {
		un := "r=" + url.QueryEscape("https://"+host+"/api/events") + "&e=" + url.QueryEscape(exp)
		raw, _ := base64.StdEncoding.DecodeString(ks["key1"])
		m := hmac.New(sha256.New, raw)
		m.Write([]byte(un))
		return un + "&s=" + url.QueryEscape(base64.StdEncoding.EncodeToString(m.Sum(nil)))
	}
	for _, c := range []struct {
		n string
		h map[string]string
	}{
		{"none", map[string]string{}},
		{"key (disableLocalAuth=true)", map[string]string{"aeg-sas-key": ks["key1"]}},
		{"expired token, en-US date", map[string]string{"aeg-sas-token": sign("1/2/2020 3:04:05 PM")}},
		{"expired token, Python SDK date", map[string]string{"aeg-sas-token": sign("2020-01-02 03:04:05+00:00")}},
		{"expired token, Java SDK date", map[string]string{"aeg-sas-token": sign("1/2/2020 3:4:5 PM")}},
		{"Entra token for Key Vault", map[string]string{"Authorization": e.tok(t, "https://vault.azure.net")}},
		{"Entra token for ARM", map[string]string{"Authorization": e.tok(t, "https://management.azure.com")}},
	} {
		st, out := pub(c.h)
		t.Logf("EVENTGRID %s: %d %s", c.n, st, cut(out))
	}
	st, out := e.raw(t, "POST", "/oauth2/exchange", "grant_type=access_token&service=x.azurecr.io&access_token="+strings.TrimPrefix(e.tok(t, "https://vault.azure.net"), "Bearer "), map[string]string{"Content-Type": "application/x-www-form-urlencoded"})
	t.Logf("ACR exchange with Key Vault token: %d %s", st, cut(out))
	st, out = e.raw(t, "GET", pSub+"/resourceGroups?api-version=2021-04-01", "", map[string]string{"Authorization": e.tok(t, "https://storage.azure.com")})
	t.Logf("ARM with a storage token: %d", st)
	st, out = e.raw(t, "GET", e.url()+"ctr/blob", "", map[string]string{"Authorization": e.tok(t, "https://management.azure.com"), "x-ms-version": "2022-11-02"})
	t.Logf("blob with ARM token: %d %s", st, cut(out))
	st, out = e.raw(t, "GET", e.url()+"ctr/blob", "", map[string]string{"Authorization": e.tok(t, "https://storage.azure.com/"), "x-ms-version": "2022-11-02"})
	t.Logf("GOOD blob with storage token: %d", st)

	for _, u := range [][3]string{
		{"GET", "ns.servicebus.windows.net", "/q/messages/head"}, {"POST", "ns.servicebus.windows.net", "/q/messages"},
		{"GET", "s.search.windows.net", "/indexes?api-version=2023-11-01"}, {"GET", "c.openai.azure.com", "/openai/models?api-version=2024-02-01"},
		{"GET", "c.cognitiveservices.azure.com", "/openai/deployments"}, {"POST", "k.eastus.kusto.windows.net", "/v2/rest/query"},
		{"POST", "k.eastus.kusto.windows.net", "/v1/rest/mgmt"}, {"GET", "adb-1.azuredatabricks.net", "/api/2.0/clusters/list"},
		{"GET", "v.vault.azure.net", "/secrets?api-version=7.4"}, {"GET", "v.vault.azure.net", "/deletedsecrets?api-version=7.4"},
		{"GET", "r.azurecr.io", "/v2/"}, {"GET", "r.azurecr.io", "/acr/v1/_catalog"}, {"DELETE", "r.azurecr.io", "/v2/x/manifests/y"},
		{"GET", "a.blob.core.windows.net", "/?comp=list"}, {"GET", "a.queue.core.windows.net", "/?comp=list"}, {"GET", "a.table.core.windows.net", "/Tables"},
		{"GET", "a.file.core.windows.net", "/?comp=list"}, {"GET", "a.dfs.core.windows.net", "/fs?resource=filesystem"},
		{"GET", "a.documents.azure.com", "/dbs"}, {"GET", "pcosmos.documents.azure.com", "/"}, {"GET", "f.azurewebsites.net", "/api/fn"},
		{"GET", "api.loganalytics.io", "/v1/workspaces/w/query"}, {"GET", "c.azconfig.io", "/kv"}, {"GET", "graph.microsoft.com", "/v1.0/users"},
		{"GET", "n.eastus-1.eventgrid.azure.net", "/topics/t/eventsubscriptions/s:receive"}, {"GET", "h.servicebus.windows.net", "/hub/registrations"},
		{"OPTIONS", "a.blob.core.windows.net", "/ctr/blob"}, {"POST", "a.blob.core.windows.net", "/?comp=batch"},
	} {
		st, out := e.raw(t, u[0], u[2], "", map[string]string{"Host": u[1]})
		t.Logf("NOCRED %s %s%s: %d %s", u[0], u[1], u[2], st, cut(out))
	}
	_ = httptest.NewServer
}
