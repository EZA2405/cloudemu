package docsnippets

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"cloud.google.com/go/storage"
	"github.com/Azure/azure-sdk-for-go/sdk/azcore"
	"github.com/Azure/azure-sdk-for-go/sdk/azcore/arm"
	"github.com/Azure/azure-sdk-for-go/sdk/azcore/cloud"
	"github.com/Azure/azure-sdk-for-go/sdk/azcore/policy"
	"github.com/Azure/azure-sdk-for-go/sdk/resourcemanager/resources/armresources"
	"github.com/aws/aws-sdk-go-v2/aws"
	awsconfig "github.com/aws/aws-sdk-go-v2/config"
	"github.com/aws/aws-sdk-go-v2/credentials"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/databricks/databricks-sdk-go"
	dbconfig "github.com/databricks/databricks-sdk-go/config"
	"github.com/databricks/databricks-sdk-go/service/iam"
	"google.golang.org/api/option"

	"github.com/stackshy/cloudemu/v2"
	"github.com/stackshy/cloudemu/v2/config"
	cerrors "github.com/stackshy/cloudemu/v2/errors"
	"github.com/stackshy/cloudemu/v2/features/chaos"
	"github.com/stackshy/cloudemu/v2/features/inject"
	"github.com/stackshy/cloudemu/v2/features/metrics"
	"github.com/stackshy/cloudemu/v2/features/ratelimit"
	"github.com/stackshy/cloudemu/v2/features/recorder"
	"github.com/stackshy/cloudemu/v2/features/topology"
	"github.com/stackshy/cloudemu/v2/seed"
	awsserver "github.com/stackshy/cloudemu/v2/server/aws"
	azureserver "github.com/stackshy/cloudemu/v2/server/azure"
	gcpserver "github.com/stackshy/cloudemu/v2/server/gcp"
	cdriver "github.com/stackshy/cloudemu/v2/services/compute/driver"
	"github.com/stackshy/cloudemu/v2/services/cost"
	ddriver "github.com/stackshy/cloudemu/v2/services/database/driver"
	mqdriver "github.com/stackshy/cloudemu/v2/services/messagequeue/driver"
)

func TestUpload(t *testing.T) {
	ctx := t.Context()

	ts := httptest.NewServer(awsserver.NewFromProvider(cloudemu.NewAWS()))
	defer ts.Close()

	cfg, err := awsconfig.LoadDefaultConfig(ctx,
		awsconfig.WithRegion("us-east-1"),
		awsconfig.WithCredentialsProvider(credentials.NewStaticCredentialsProvider("test", "test", "")))
	if err != nil {
		t.Fatal(err)
	}

	client := s3.NewFromConfig(cfg, func(o *s3.Options) {
		o.BaseEndpoint = aws.String(ts.URL)
		o.UsePathStyle = true
	})

	if _, err := client.CreateBucket(ctx, &s3.CreateBucketInput{Bucket: aws.String("photos")}); err != nil {
		t.Fatal(err)
	}
}

func TestGCP(t *testing.T) {
	ctx := t.Context()
	ts := httptest.NewServer(gcpserver.NewFromProvider(
		cloudemu.NewGCP(config.WithProjectID("my-project"), config.WithGCPProjects("team-a"))))
	defer ts.Close()

	client, err := storage.NewClient(ctx,
		option.WithEndpoint(ts.URL+"/storage/v1/"),
		option.WithoutAuthentication())
	if err != nil {
		t.Fatal(err)
	}
	for _, p := range []string{"my-project", "team-a"} {
		if err := client.Bucket("b-"+p).Create(ctx, p, nil); err != nil {
			t.Fatal(p, err)
		}
	}
}

type fakeCred struct{}

func (fakeCred) GetToken(context.Context, policy.TokenRequestOptions) (azcore.AccessToken, error) {
	return azcore.AccessToken{Token: "test", ExpiresOn: time.Now().Add(time.Hour)}, nil
}

func TestAzure(t *testing.T) {
	const sub = "11111111-2222-3333-4444-555555555555"

	ts := httptest.NewTLSServer(azureserver.NewFromProvider(
		cloudemu.NewAzure(config.WithAzureSubscriptions(sub))))
	defer ts.Close()

	opts := &arm.ClientOptions{ClientOptions: azcore.ClientOptions{
		Cloud: cloud.Configuration{Services: map[cloud.ServiceName]cloud.ServiceConfiguration{
			cloud.ResourceManager: {Endpoint: ts.URL, Audience: "https://management.azure.com"},
		}},
		Transport: ts.Client(),
	}}

	for id, want := range map[string]string{sub: "", "99999999-2222-3333-4444-555555555555": "SubscriptionNotFound"} {
		groups, err := armresources.NewResourceGroupsClient(id, fakeCred{}, opts)
		if err != nil {
			t.Fatal(err)
		}
		_, err = groups.CreateOrUpdate(t.Context(), "rg", armresources.ResourceGroup{Location: aws.String("eastus")}, nil)
		if (want == "") != (err == nil) || err != nil && !strings.Contains(err.Error(), want) {
			t.Fatalf("%s: %v, want %q", id, err, want)
		}
	}
}

func TestDatabricks(t *testing.T) {
	ts := httptest.NewServer(azureserver.NewFromProvider(cloudemu.NewAzure()))
	defer ts.Close()

	w, err := databricks.NewWorkspaceClient(&databricks.Config{
		Host:        ts.URL,
		Token:       "test",
		Credentials: dbconfig.PatCredentials{},
	})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := w.CurrentUser.Me(t.Context(), iam.MeRequest{}); err != nil {
		t.Fatal(err)
	}
}

func TestSomeServicesAndOwnHandler(t *testing.T) {
	aws := cloudemu.NewAWS()
	srv := awsserver.New(awsserver.Drivers{S3: aws.S3, DynamoDB: aws.DynamoDB})
	_ = srv

	emu := awsserver.NewFromProvider(cloudemu.NewAWS())
	myService := func(w http.ResponseWriter, _ *http.Request) { w.WriteHeader(http.StatusTeapot) }

	ts := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if strings.HasPrefix(r.URL.Path, "/my/v1/") {
			myService(w, r)
			return
		}
		emu.ServeHTTP(w, r)
	}))
	defer ts.Close()
	r, err := http.Get(ts.URL + "/my/v1/x")
	if err != nil || r.StatusCode != http.StatusTeapot {
		t.Fatal(r, err)
	}
}

func TestLibrary(t *testing.T) {
	ctx := t.Context()
	cloud := cloudemu.NewAWS()

	err := cloud.S3.CreateBucket(ctx, "photos")
	if err != nil {
		t.Fatal(err)
	}
	err = cloud.S3.PutObject(ctx, "photos", "hello.txt", []byte("Hello!"), "text/plain", nil)
	if err != nil {
		t.Fatal(err)
	}
	obj, err := cloud.S3.GetObject(ctx, "photos", "hello.txt")
	if s := fmt.Sprintf("%s (%d bytes)", obj.Data, obj.Info.Size); err != nil || s != "Hello! (6 bytes)" {
		t.Fatal(s, err)
	}

	vms, err := cloud.EC2.RunInstances(ctx, cdriver.InstanceConfig{
		ImageID:      "ami-12345678",
		InstanceType: "t2.micro",
		Tags:         map[string]string{"Name": "my-server"},
	}, 1)
	if err != nil {
		t.Fatal(err)
	}
	t.Log(vms[0].ID, vms[0].State)

	if err = cloud.DynamoDB.CreateTable(ctx, ddriver.TableConfig{Name: "users", PartitionKey: "id", SortKey: "email"}); err != nil {
		t.Fatal(err)
	}
	if err = cloud.DynamoDB.PutItem(ctx, "users", map[string]any{
		"id": "u1", "email": "ada@example.com", "name": "Ada",
	}); err != nil {
		t.Fatal(err)
	}
	result, err := cloud.DynamoDB.Query(ctx, ddriver.QueryInput{
		Table: "users",
		KeyCondition: ddriver.KeyCondition{
			PartitionKey: "id", PartitionVal: "u1",
			SortOp: "BEGINS_WITH", SortVal: "ada",
		},
	})
	if err != nil || result.Count != 1 {
		t.Fatal(result, err)
	}

	_, err = cloud.S3.GetObject(ctx, "no-such-bucket", "key")
	if !cerrors.IsNotFound(err) || cerrors.GetCode(err) != cerrors.NotFound {
		t.Fatal(err)
	}

	azure, gcp := cloudemu.NewAzure(), cloudemu.NewGCP()
	for _, c := range []interface {
		CreateBucket(context.Context, string) error
	}{azure.BlobStorage, gcp.GCS} {
		if err := c.CreateBucket(ctx, "photos"); err != nil {
			t.Fatal(err)
		}
	}
	_ = topology.New(azure.VirtualMachines, azure.VNet, azure.DNS)
	_ = topology.New(gcp.GCE, gcp.VPC, gcp.CloudDNS)

	engine := topology.New(cloud.EC2, cloud.VPC, cloud.Route53)
	res, err := engine.CanConnect(ctx, topology.ConnectivityQuery{
		SrcInstanceID: vms[0].ID, DstInstanceID: vms[0].ID, Protocol: "tcp", Port: 5432,
	})
	if err == nil {
		t.Log(res.Allowed, res.Reason, res.Path, res.SGVerdict, res.ACLVerdict)
	}
	_, _ = engine.TraceRoute(ctx, vms[0].ID, "8.8.8.8")
	_, _ = engine.EvaluateSecurityGroups(ctx, "sg-web", "sg-db", 5432, "tcp")
	_, _ = engine.EvaluateNetworkACL(ctx, "acl-1", "10.0.1.5", "10.0.2.9", 5432, "tcp", true)
	_, _ = engine.Resolve(ctx, "api.example.com")

	if _, err := cloud.ResourceDiscovery.ListAll(ctx); err != nil {
		t.Fatal(err)
	}
	if _, err := cloud.ResourceDiscovery.SearchByTag(ctx, "env", "prod"); err != nil {
		t.Fatal(err)
	}
	_ = seed.Target{Storage: cloud.S3, Database: cloud.DynamoDB, Secrets: cloud.SecretsManager, Compute: cloud.EC2}
	_ = seed.LoadFS

	tracker := cost.New()
	tracker.Record("storage", "PutObject", 100)
	tracker.SetRate("compute", "RunInstances", 0.0464)
	t.Log(tracker.TotalCost(), tracker.CostByService())
	_ = cost.Estimate
	_ = cloud.ServiceQuotas.SetQuotaValue
}

func TestClock(t *testing.T) {
	ctx := t.Context()
	clock := config.NewFakeClock(time.Date(2026, 1, 1, 0, 0, 0, 0, time.UTC))
	aws := cloudemu.NewAWS(config.WithClock(clock), config.WithRegion("eu-west-1"))
	q, err := aws.SQS.CreateQueue(ctx, mqdriver.QueueConfig{Name: "q.fifo", FIFO: true})
	if err != nil {
		t.Fatal(err)
	}
	msg := mqdriver.SendMessageInput{QueueURL: q.URL, Body: "x", GroupID: "g", DeduplicationID: "d"}

	a, err := aws.SQS.SendMessage(ctx, msg)
	if err != nil {
		t.Fatal(err)
	}
	b, _ := aws.SQS.SendMessage(ctx, msg)
	clock.Advance(6 * time.Minute)
	c, _ := aws.SQS.SendMessage(ctx, msg)
	if a.MessageID != b.MessageID || a.MessageID == c.MessageID {
		t.Fatal(a, b, c)
	}
}

func TestInterceptors(t *testing.T) {
	ctx, data := t.Context(), []byte("cat")
	clock := config.RealClock{}
	rec := recorder.New(clock)           // remembers every call
	col := metrics.NewCollector(clock)   // counts calls, errors and duration
	lim := ratelimit.New(100, 10, clock) // 100 requests a second, 10 at once
	inj := inject.NewInjector()          // makes single calls fail
	eng := chaos.New(clock)              // outages that end by themselves
	defer eng.Stop()

	aws := cloudemu.NewAWS(config.WithInterceptors(rec, col, lim, inj, eng))
	inj.Set(inject.Rule{Service: "storage", Operation: "GetObject"},
		cerrors.New(cerrors.Throttled, "slow down"), inject.NewNthCall(5))

	_ = aws.S3.CreateBucket(ctx, "photos")
	_ = aws.S3.PutObject(ctx, "photos", "cat.jpg", data, "image/jpeg", nil)
	if n := rec.CallCountFor("storage", "PutObject"); n != 1 {
		t.Fatal(n)
	}
	t.Log(metrics.NewQuery(col).ByName("calls_total").ByLabel("native", "s3").Count())
	bad := 0
	for range 5 {
		if _, err := aws.S3.GetObject(ctx, "photos", "cat.jpg"); err != nil {
			bad++
		}
	}
	if bad != 1 {
		t.Fatal("failed gets", bad)
	}

	outage := eng.Apply(chaos.Only(chaos.Filter{Native: "s3"},
		chaos.ServiceOutage("storage", 5*time.Second)))
	err := aws.S3.CreateBucket(ctx, "more")
	if !errors.Is(err, chaos.ErrChaosInjected) {
		t.Fatal(err)
	}
	outage.Stop()
	if err := aws.S3.CreateBucket(ctx, "more"); err != nil {
		t.Fatal(err)
	}
	_ = []any{inject.Always{}, inject.NewCountdown(3), inject.NewProbabilistic(0.1), chaos.LatencySpike, chaos.ProbabilisticFailure, chaos.Throttle, chaos.Composite, eng.Recorded, eng.Reset}
}
