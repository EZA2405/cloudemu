package azure

import (
	"bytes"
	"context"
	"io"
	"net/http"
	"strings"
	"testing"
	"time"

	"github.com/Azure/azure-sdk-for-go/sdk/azcore/to"
	"github.com/Azure/azure-sdk-for-go/sdk/data/aztables"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/blockblob"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/sas"

	"github.com/stackshy/cloudemu/v2/config"
	"github.com/stackshy/cloudemu/v2/internal/sdkconfig"
	storagedriver "github.com/stackshy/cloudemu/v2/services/storage/driver"
)

func zzDo(t *testing.T, e *storageAuthEnv, method, target, body string, h map[string]string) string {
	t.Helper()
	req, _ := http.NewRequest(method, e.url()+target, strings.NewReader(body))
	for k, v := range h {
		req.Header.Set(k, v)
	}
	if v := h["Host"]; v != "" {
		req.Host, req.URL.Path = v, strings.TrimPrefix(req.URL.Path, "/"+storageTestAccount)
	}
	resp, err := e.srv.Client().Do(req)
	if err != nil {
		return err.Error()
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(resp.Body)
	return strings.ReplaceAll(resp.Status+" ["+resp.Header.Get("X-Ms-Error-Code")+"] "+string(b[:min(len(b), 400)]), "\n", " ")
}

func TestZZProbe(t *testing.T) {
	ctx := context.Background()
	e := newStorageAuthEnv(t, true, config.RealClock{})
	c := e.withBlob(t)
	bb := c.ServiceClient().NewContainerClient("ctr").NewBlockBlobClient("blob")
	read := func(name string) string {
		r, err := c.DownloadStream(ctx, "ctr", name, nil)
		if err != nil {
			return "ERR " + err.Error()[:60]
		}
		b, _ := io.ReadAll(r.Body)
		return string(b)
	}

	t.Log("01 plain get, l only:", zzDo(t, e, "GET", "ctr/blob?"+e.signedQuery("sp", "l"), "", nil))
	t.Log("02 get comp=list, l only:", zzDo(t, e, "GET", "ctr/blob?comp=list&"+e.signedQuery("sp", "l"), "", nil))
	put := "ctr/cp1?" + e.signedQuery("sp", "rw")
	t.Log("03 copy src comp=list l only:", zzDo(t, e, "PUT", put, "", map[string]string{"X-Ms-Copy-Source": e.url() + "ctr/blob?comp=list&" + e.signedQuery("sp", "l")}), read("cp1"))
	put = "ctr/cp2?" + e.signedQuery("sp", "rw")
	t.Log("04 copy src comp=tags t only:", zzDo(t, e, "PUT", put, "", map[string]string{"X-Ms-Copy-Source": e.url() + "ctr/blob?comp=tags&" + e.signedQuery("sp", "t")}), read("cp2"))
	t.Log("05 head comp=tags t only:", zzDo(t, e, "HEAD", "ctr/blob?comp=tags&"+e.signedQuery("sp", "t"), "", nil))
	t.Log("06 set metadata, c only:", zzDo(t, e, "PUT", "ctr/blob?comp=metadata&"+e.signedQuery("sp", "c"), "", map[string]string{"X-Ms-Meta-A": "b"}))
	t.Log("07 empty sp get:", zzDo(t, e, "GET", "ctr/blob?"+e.signedQuery("sp", ""), "", nil))

	// snapshot
	snap, err := bb.CreateSnapshot(ctx, nil)
	if err != nil {
		t.Fatal(err)
	}
	sn := *snap.Snapshot
	if _, err := bb.Upload(ctx, streamOf("live"), &blockblob.UploadOptions{}); err != nil {
		t.Fatal(err)
	}
	cred, _ := azblob.NewSharedKeyCredential(storageTestAccount, e.key)
	csas, err := sas.BlobSignatureValues{ContainerName: "ctr", ExpiryTime: time.Now().UTC().Add(time.Hour), Permissions: to.Ptr(sas.ContainerPermissions{Read: true, List: true}).String()}.SignWithSharedKey(cred)
	if err != nil {
		t.Fatal(err)
	}
	cc, err := azblob.NewClientWithNoCredential(e.url()+"?"+csas.Encode(), &azblob.ClientOptions{ClientOptions: sdkconfig.AzureClientOptions(e.srv.URL, e.srv.Client()).ClientOptions})
	if err != nil {
		t.Fatal(err)
	}
	b2 := cc.ServiceClient().NewContainerClient("ctr").NewBlobClient("blob")
	_, err = b2.DownloadStream(ctx, nil)
	t.Log("08 SDK container SAS reads blob:", err)
	b3, _ := b2.WithSnapshot(sn)
	_, err = b3.DownloadStream(ctx, nil)
	t.Log("09 SDK container SAS reads snapshot:", err)
	ssas := e.signedQuery("sr", "bs", "sp", "r", "snapshot", sn)
	t.Log("10 snapshot SAS reads snapshot:", zzDo(t, e, "GET", "ctr/blob?"+ssas, "", nil))
	put = "ctr/cp3?" + e.signedQuery("sp", "rw")
	t.Log("11 copy with snapshot SAS:", zzDo(t, e, "PUT", put, "", map[string]string{"X-Ms-Copy-Source": e.url() + "ctr/blob?" + ssas}), "copied content:", read("cp3"), "(snapshot is data, live is live)")
	put = "ctr/cp4?" + e.signedQuery("sp", "rw")
	t.Log("12 copy, container SAS + snapshot:", zzDo(t, e, "PUT", put, "", map[string]string{"X-Ms-Copy-Source": e.url() + "ctr/blob?snapshot=" + strings.ReplaceAll(sn, ":", "%3A") + "&" + csas.Encode()}))
	t.Log("13 delete with snapshot SAS:", zzDo(t, e, "DELETE", "ctr/blob?"+e.signedQuery("sr", "bs", "sp", "d", "snapshot", sn), "", map[string]string{"X-Ms-Delete-Snapshots": "include"}), "live:", read("blob"))

	// queue
	if err := func() error {
		s := zzDo(t, e, "PUT", "que?"+e.signedQuery("ss", "q", "srt", "sco", "sp", "rwdlacup"), "", map[string]string{"User-Agent": "azsdk-go-azqueue/v1.0.0", "Host": storageTestAccount + ".queue.core.windows.net"})
		t.Log("queue create:", s)
		return nil
	}(); err != nil {
		t.Fatal(err)
	}
	qh := map[string]string{"Host": storageTestAccount + ".queue.core.windows.net"}
	t.Log("queue post:", zzDo(t, e, "POST", "que/messages?"+e.signedQuery("ss", "q", "srt", "sco", "sp", "a"), "<QueueMessage><MessageText>hi</MessageText></QueueMessage>", qh))
	rs := e.signedQuery("ss", "q", "srt", "sco", "sp", "r")
	t.Log("14 r only dequeue:", zzDo(t, e, "GET", "que/messages?"+rs, "", qh))
	t.Log("15 r only peekonly=True:", zzDo(t, e, "GET", "que/messages?peekonly=True&"+rs, "", qh))
	t.Log("16 peek after:", zzDo(t, e, "GET", "que/messages?peekonly=true&"+rs, "", qh))

	// table select
	key := storagedriver.AzureContainerKey(storageTestAccount, "mine")
	if err := e.cloud.TableStorage.CreateTable(ctx, key); err != nil {
		t.Fatal(err)
	}
	for _, pk := range []string{"a", "m", "z"} {
		if _, err := e.cloud.TableStorage.InsertEntity(ctx, key, pk, "r", map[string]any{"PartitionKey": pk, "RowKey": "r", "Secret": "S-" + pk}); err != nil {
			t.Fatal(err)
		}
	}
	th := map[string]string{"Host": storageTestAccount + ".table.core.windows.net", "Accept": "application/json"}
	t.Log("17 epk=m query:", zzDo(t, e, "GET", "mine()?"+e.signedQuery("tn", "mine", "sp", "r", "epk", "m"), "", th))
	t.Log("18 epk=m query $select=Secret:", zzDo(t, e, "GET", "mine()?$select=Secret&"+e.signedQuery("tn", "mine", "sp", "r", "epk", "m"), "", th))
	t.Log("19 spk=epk=m query $select=Secret:", zzDo(t, e, "GET", "mine()?$select=Secret&"+e.signedQuery("tn", "mine", "sp", "r", "spk", "m", "epk", "m"), "", th))
	mp := map[string]string{"Content-Type": "multipart/mixed; boundary=b"}
	inner := strings.ReplaceAll(e.batch("POST", "$batch"), "(PartitionKey='p',RowKey='r')", "")
	t.Log("20 batch in batch, r only:", zzDo(t, e, "POST", "$batch?"+e.signedQuery("tn", "mine", "sp", "r"), inner, mp))
	t.Log("21 delete via lower-case table:", zzDo(t, e, "DELETE", "MINE(PartitionKey='a',RowKey='r')?"+e.signedQuery("tn", "mine", "sp", "d", "spk", "m"), "", map[string]string{"Host": th["Host"], "If-Match": "*"}))
	t.Log("22 HEAD entity outside range:", zzDo(t, e, "HEAD", "mine(PartitionKey='a',RowKey='r')?"+e.signedQuery("tn", "mine", "sp", "r", "spk", "m"), "", th))
	t.Log("23 user delegation:", zzDo(t, e, "GET", "ctr/blob?skoid=x&"+e.signedQuery("sp", "r"), "", nil))
	if err := e.cloud.BlobStorage.SetContainerAccessPolicy(ctx, storagedriver.AzureContainerKey(storageTestAccount, "ctr"), "blob", nil); err != nil {
		t.Fatal(err)
	}
	t.Log("24 anonymous tags of public blob:", zzDo(t, e, "GET", "ctr/cp1?comp=tags", "", nil))
	_ = aztables.ClientOptions{}
}

type zzStream struct{ *bytes.Reader }

func (zzStream) Close() error { return nil }

func streamOf(s string) io.ReadSeekCloser { return zzStream{bytes.NewReader([]byte(s))} }

func TestZZCosmosReadOnly(t *testing.T) {
	ctx := context.Background()
	e := newDataPlaneAuthEnv(t, true)
	primary, ro := e.cosmosAccount("")
	cosmosFixture(t, e.cosmos(primary, nil))
	for _, k := range []string{primary, ro} {
		c := e.cosmos(k, nil)
		db, _ := c.NewDatabase("db")
		p, err := db.NewQueryContainersPager("select * from c", nil).NextPage(ctx)
		t.Log("containers pager:", len(p.Containers), err)
		_, err = cosmosItems(t, c).ReadThroughput(ctx, nil)
		t.Log("throughput:", err != nil)
	}
	for _, hd := range []string{"SharedAccessKey"} {
		key := e.gridTopic(`"disableLocalAuth":true`)
		_ = hd
		t.Log("grid key, local auth off:", sdkStatus(e.publishWithKey(key)), "sas:", sdkStatus(e.publishWithSAS(gridSAS(t, key, time.Now().Add(time.Hour).UTC().Format("1/2/2006 3:04:05 PM -07:00")))), "entra:", e.publishWithToken("https://eventgrid.azure.net"), "entra slash:", e.publishWithToken("https://eventgrid.azure.net/"))
	}
}
