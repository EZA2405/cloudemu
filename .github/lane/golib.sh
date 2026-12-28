set +e
ROOT=$PWD; W=$(mktemp -d); FAILS=0
export AWS_EC2_METADATA_DISABLED=true AWS_PAGER="" CLOUDSDK_CONFIG=$W/gcloud CLOUDSDK_CORE_DISABLE_PROMPTS=1 KUBECONFIG=$W/kubeconfig CHECKPOINT_DISABLE=1
export AWS_CONFIG_FILE=$W/none AWS_SHARED_CREDENTIALS_FILE=$W/none
# snip FILE LINE: the fenced block that starts at LINE, as a reader copies it
snip() { awk -v n="$2" 'NR==n{on=1;next} on&&/^ *```/{exit} on{print}' "$ROOT/$1"; }
# run LABEL FILE: run a block with bash -e, show the end of its output
run() { local o=$W/out rc; ( cd "${DIR:-$W}" && timeout "${T:-120}" bash -eo pipefail "$2" ) > "$o" 2>&1 < /dev/null; rc=$?
  if [ $rc = "${WANT:-0}" ]; then echo "ok    $1"; else echo "BAD($rc) $1"; FAILS=$((FAILS+1)); fi; tail -n "${N:-4}" "$o" | cut -c1-260 | sed 's/^/      | /'; return $rc; }
# t FILE LINE [sed]: run a documented block, placeholders filled in by sed
t() { snip "$1" "$2" | sed -E "${3:-;}" > "$W/s.sh"; [ -s "$W/s.sh" ] || { echo "BAD empty block $1:$2"; FAILS=$((FAILS+1)); return; }; run "$1:$2" "$W/s.sh"; }
c() { printf '%s\n' "$1" > "$W/c.sh"; run "$1" "$W/c.sh"; }
off() { export HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 NO_PROXY=127.0.0.1,localhost,.localhost no_proxy=127.0.0.1,localhost,.localhost; }
on() { unset HTTPS_PROXY HTTP_PROXY https_proxy http_proxy; }
up() { ( cd "${DIR:-$W}" && exec "$@" ) > "$W/serve.log" 2>&1 & SP=$!; for _ in $(seq 100); do curl -s -o /dev/null "http://127.0.0.1:${PT:-4566}/_cloudemu/health" && return; sleep .3; done; echo "BAD server did not start: $*"; tail -5 "$W/serve.log"; FAILS=$((FAILS+1)); }
down() { kill -INT $SP; wait $SP 2>/dev/null; }
end() { echo "FAILS=$FAILS"; exit $((FAILS>0)); }
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_REGION=us-east-1
# fill: lines "@@ FILE LINE" in stdin become that documented block ("@+" keeps only the added lines of a diff)
fill() { while IFS= read -r l; do case "$l" in '@@ '*) set -- $l; snip $2 $3;; '@+ '*) set -- $l; snip $2 $3 | sed -E '/^-/d;s/^\+/ /';; *) printf '%s\n' "$l";; esac; done; }
unset AWS_ENDPOINT_URL
mkdir -p internal/doctry/testdata internal/doctry2; cp seed/testdata/fixtures.json internal/doctry/testdata/
D=internal/doctry
fill > $D/a_test.go <<'X'
package doctry

import (
	"bytes"
	"context"
	"embed"
	"errors"
	"fmt"
	"testing"
	"time"

	"github.com/stackshy/cloudemu/v2"
	"github.com/stackshy/cloudemu/v2/config"
	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/features/chaos"
	"github.com/stackshy/cloudemu/v2/features/inject"
	"github.com/stackshy/cloudemu/v2/features/metrics"
	"github.com/stackshy/cloudemu/v2/features/ratelimit"
	"github.com/stackshy/cloudemu/v2/features/recorder"
	"github.com/stackshy/cloudemu/v2/features/topology"
	"github.com/stackshy/cloudemu/v2/persist"
	"github.com/stackshy/cloudemu/v2/seed"
	cdriver "github.com/stackshy/cloudemu/v2/services/compute/driver"
	"github.com/stackshy/cloudemu/v2/services/cost"
	ddriver "github.com/stackshy/cloudemu/v2/services/database/driver"
	"github.com/stackshy/cloudemu/v2/services/messagequeue/driver"
	ndriver "github.com/stackshy/cloudemu/v2/services/networking/driver"
)

func TestDetailsRecorder(t *testing.T) {
@@ docs/architecture-details.md 83
	_ = aws
}

func TestChaos(t *testing.T) {
	ctx := t.Context()
@@ docs/chaos.md 90
	if !errors.Is(err, chaos.ErrChaosInjected) { t.Fatal(err) }
	if err := aws.S3.CreateBucket(ctx, "photos"); err != nil { t.Fatal(err) }
@@ docs/chaos.md 115
	if err := aws.S3.CreateBucket(ctx, "photos2"); err != nil { t.Fatal(err) }
}

func TestIAM(t *testing.T) {
	ctx := t.Context()
	aws := cloudemu.NewAWS()
@@ docs/features.md 44
	t.Log(ok, err)
@@ docs/features.md 56
	got, err := aws.SQS.ListQueues(ctx, "")
	if err != nil || len(got) != 2 { t.Fatal(got, err) }
}

func TestCost(t *testing.T) {
@@ docs/features.md 96
	if tracker.TotalCost() == 0 { t.Fatal("no cost") }
}

func TestInterceptors(t *testing.T) {
	ctx := t.Context()
	data := []byte("x")
	func() {
@@ docs/features.md 109
	if n := rec.CallCountFor("storage", "PutObject"); n != 1 { t.Error("calls", n) }
	if n := metrics.NewQuery(col).ByName("calls_total").ByLabel("native", "s3").Count(); n != 1 { t.Error("metric", n) }
	}()
}

func TestFifo(t *testing.T) {
	ctx := t.Context()
	var msg driver.SendMessageInput
@@ docs/features.md 144
	_ = aws
}

func TestDiscovery(t *testing.T) {
	ctx := t.Context()
	aws := cloudemu.NewAWS()
@@ docs/features.md 171
	t.Log(all, prod)
}

func TestStarted(t *testing.T) {
	ctx := t.Context()
	cloud := cloudemu.NewAWS()
@@BODY
	if err != nil || result.Count != 1 { t.Fatal(err, result) }
	func() {
@@BODY2
		t.Log("no error matched", err)
	}()
	{
@@ docs/getting-started.md 140
	_ = cloud
	}
}

//go:embed testdata/fixtures.json
var fixtures embed.FS

func TestSeed(t *testing.T) {
	ctx := t.Context()
	cloud := cloudemu.NewAWS()
@@SEED
	if err != nil { t.Fatal(err) }
}

func TestPersist(t *testing.T) {
	ctx := t.Context()
	if err := func() error {
@@ docs/persistence.md 225
	}(); err != nil { t.Fatal(err) }
}

func TestTopology(t *testing.T) {
	ctx := t.Context()
	cloud := cloudemu.NewAWS()
	must := func(err error) { t.Helper(); if err != nil { t.Fatal(err) } }
	vpc, err := cloud.VPC.CreateVPC(ctx, ndriver.VPCConfig{CIDRBlock: "10.0.0.0/16"}); must(err)
	sub, err := cloud.VPC.CreateSubnet(ctx, ndriver.SubnetConfig{VPCID: vpc.ID, CIDRBlock: "10.0.1.0/24", AvailabilityZone: "us-east-1a"}); must(err)
	sg, err := cloud.VPC.CreateSecurityGroup(ctx, ndriver.SecurityGroupConfig{Name: "a", Description: "a", VPCID: vpc.ID}); must(err)
	must(cloud.VPC.AddIngressRule(ctx, sg.ID, ndriver.SecurityRule{Protocol: "tcp", FromPort: 5432, ToPort: 5432, CIDR: "10.0.0.0/16"}))
	vms, err := cloud.EC2.RunInstances(ctx, cdriver.InstanceConfig{ImageID: "ami-12345678", InstanceType: "t2.micro", SubnetID: sub.ID, SecurityGroups: []string{sg.ID}}, 2); must(err)
	web, db := vms[0], vms[1]
@@ docs/topology.md 46
	t.Log("finding 7: ACLVerdict nil:", result.ACLVerdict == nil)
	{
		v, err := engine.EvaluateSecurityGroups(ctx, sg.ID, sg.ID, 5432, "tcp")
		t.Log("finding 7: EvaluateSecurityGroups with a 10.0.0.0/16 rule:", v, err)
	}
	{
@@ docs/topology.md 64
	t.Log(hops, verdict, acl, ips, err)
	}
	az, gc := cloudemu.NewAzure(), cloudemu.NewGCP()
	_ = topology.New(az.VirtualMachines, az.VNet, az.DNS)
	_ = topology.New(gc.GCE, gc.VPC, gc.CloudDNS)
	aws := cloud
	if err := aws.ServiceQuotas.SetQuotaValue("ec2", "L-1216C47A", 5); err != nil { t.Log("quota:", err) }
}

var _ = context.Background
var _ = fmt.Sprint
var _ = bytes.NewReader
var _ = time.Now
var _ = seed.Apply
var _ = persist.Freeze
var _ = cost.New
var _ = ddriver.TableConfig{}
var _ = config.RealClock{}
var _ = inject.NewInjector
var _ = ratelimit.New
var _ = recorder.New
var _ = cerrors.IsNotFound
X
# blocks that open with their own import lines or an embed line: keep the statements only
snip docs/getting-started.md 90 | sed '1,/^)/d' > $W/b1; snip docs/getting-started.md 123 | sed 1d > $W/b2
snip docs/standalone-server-reference.md 112 | sed 1,3d > $W/b3
sed -i -e "/^@@BODY$/{r $W/b1
d}" -e "/^@@BODY2$/{r $W/b2
d}" -e "/^@@SEED$/{r $W/b3
d}" $D/a_test.go
sed -n 14,45p docs/sdk-server.md >/dev/null
snip docs/sdk-server.md 9 | sed '1i package doctry2' > internal/doctry2/s3_test.go
fill > internal/doctry2/b_test.go <<'X'
package doctry2

import (
	"context"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/storage"
	"github.com/Azure/azure-sdk-for-go/sdk/azcore"
	"github.com/Azure/azure-sdk-for-go/sdk/azcore/arm"
	"github.com/Azure/azure-sdk-for-go/sdk/azcore/cloud"
	"github.com/Azure/azure-sdk-for-go/sdk/azcore/policy"
	"github.com/Azure/azure-sdk-for-go/sdk/resourcemanager/resources/armresources"
	awssdk "github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/databricks/databricks-sdk-go"
	dbconfig "github.com/databricks/databricks-sdk-go/config"
	"github.com/databricks/databricks-sdk-go/service/compute"
	"google.golang.org/api/option"

	"github.com/stackshy/cloudemu/v2"
	"github.com/stackshy/cloudemu/v2/config"
	awsserver "github.com/stackshy/cloudemu/v2/server/aws"
	azureserver "github.com/stackshy/cloudemu/v2/server/azure"
	gcpserver "github.com/stackshy/cloudemu/v2/server/gcp"
)

@@ docs/sdk-server.md 91

func TestGCS(t *testing.T) {
	ctx := t.Context()
@@ docs/sdk-server.md 52
	if err != nil { t.Fatal(err) }
	if err := client.Bucket("b").Create(ctx, "my-project", nil); err != nil { t.Fatal(err) }
}

func TestAzure(t *testing.T) {
@@ docs/sdk-server.md 72
	if err != nil { t.Fatal(err) }
	loc := "eastus"
	if _, err := groups.CreateOrUpdate(t.Context(), "g", armresources.ResourceGroup{Location: &loc}, nil); err != nil { t.Fatal(err) }
}

func TestDatabricks(t *testing.T) {
@@DBX
	if err != nil { t.Fatal(err) }
	if _, err := w.Clusters.ListAll(t.Context(), compute.ListClustersRequest{}); err != nil { t.Fatal(err) }
}

func TestSome(t *testing.T) {
	aws := cloudemu.NewAWS()
	myService := func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(204) }
@@ docs/sdk-server.md 124
	_ = srv
@@ docs/sdk-server.md 134
	defer ts.Close()
	r, err := http.Get(ts.URL + "/my/v1/x")
	if err != nil || r.StatusCode != 204 { t.Fatal(err) }
}

func TestREADME(t *testing.T) {
@@ README.md 155
	ctx := t.Context()
	aws := struct{ String func(string) *string }{awssdk.String}
	cfg := awssdk.Config{Region: "us-east-1"}
	{
@+ README.md 95
	_ = client
	}
	{
@+ README.md 123
	_ = gcs
	}
	{
@@ README.md 132
	_ = cloudCfg
	}
	{
@@ docs/integration.md 23
	_ = client
	}
	{
@@ docs/integration.md 40
	_, _ = client, err
	}
	{
@@ docs/integration.md 54
	_ = opts
	}
	_ = func() *s3.Client {
@@ docs/integration.md 78
	}
}

@@ docs/integration.md 99

func TestStart(t *testing.T) { startCloudEmu(t) }

var _ = os.Getenv
var _ = context.Background
var _ = config.WithProjectID
var _ = time.Now
var _ = strings.HasPrefix
X
snip docs/sdk-server.md 105 | sed 's/config\.PatCredentials/dbconfig.PatCredentials/' > $W/b4
sed -i -e "/^@@DBX$/{r $W/b4
d}" internal/doctry2/b_test.go
T=1200 N=40 c "cd $ROOT && go test -v -count=1 ./internal/doctry ./internal/doctry2 2>&1 | grep -v '^=== '"
rm -rf internal/doctry internal/doctry2
echo "## contributing"
snip CONTRIBUTING.md 56 > $W/s.sh; T=1500 N=6 DIR=$ROOT run CONTRIBUTING:56 $W/s.sh
T=900 N=6 DIR=$ROOT t docs/real-user-tests.md 7
git status --short | head -5
echo "## engines server from source"
for a in '--db=postgres --cache=redis' '--functions=subprocess' '--storage=localfs --storage-dir ./objects' '--all-real'; do
 ( cd contrib/server && go build -o /tmp/ces . ); DIR=$W up /tmp/ces $a; echo "ok    go run . $a"; grep -A7 '^engines' $W/serve.log
 case "$a" in *redis*) aws --endpoint-url http://127.0.0.1:4566 rds create-db-instance --db-instance-identifier d --engine postgres --db-instance-class db.t3.micro --allocated-storage 20 --master-username ada --master-user-password secret123 --db-name app >/dev/null; c 'PGPASSWORD=secret123 psql "host=127.0.0.1 port=5432 user=ada dbname=app sslmode=disable" -Atc "select 42"';;
 *localfs*) c 'aws --endpoint-url http://127.0.0.1:4566 s3 mb s3://pics; echo x | aws --endpoint-url http://127.0.0.1:4566 s3 cp - s3://pics/Reports/q3.txt; find objects -type f';; esac; down; done
echo "## images"
T=1500 N=2 c "cd $ROOT && $(snip CONTRIBUTING.md 63 | head -1)"
docker tag cloudemu:local cloudemu/cloudemu:latest; docker tag cloudemu:local ghcr.io/stackshy/cloudemu:latest
d() { local n=$1 l=$2 port; snip "$n" "$l" | sed 's/^docker run/docker run -d --name dt/;s/^  *docker run/docker run -d --name dt/' > $W/s.sh; docker rm -f dt >/dev/null 2>&1; T=60 N=1 run "$n:$l" $W/s.sh; sleep "${S:-6}"
 for port in $(docker port dt | sed 's/.*://' | sort -u); do case $port in 4568|4570) u=https;; *) u=http;; esac; echo "      | :$port $(curl -sk -o /dev/null -w '%{http_code}' $u://127.0.0.1:$port/_cloudemu/health)"; done; docker logs dt 2>&1 | grep -A6 '^engines'; }
d docs/persistence.md 45
docker exec dt true 2>/dev/null; aws --endpoint-url http://127.0.0.1:4566 s3 mb s3://vol; docker stop -t 60 dt >/dev/null; d docs/persistence.md 45; c 'aws --endpoint-url http://127.0.0.1:4566 s3 ls | grep v'; docker rm -f dt >/dev/null; docker volume rm cloudemu-data >/dev/null
docker rm -f dt >/dev/null 2>&1
echo "## local-dev in compose"
T=300 N=12 DIR=$ROOT/examples/local-dev c 'docker compose up --build -d; sleep 25; docker compose logs python-app; docker compose down'
end
