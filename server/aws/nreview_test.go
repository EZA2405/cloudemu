package aws_test

import (
	"bytes"
	"encoding/base64"
	"io"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/aws/aws-sdk-go-v2/aws"
	awss3 "github.com/aws/aws-sdk-go-v2/service/s3"
	s3types "github.com/aws/aws-sdk-go-v2/service/s3/types"

	"github.com/stackshy/cloudemu/v2"
	"github.com/stackshy/cloudemu/v2/config"
	awsserver "github.com/stackshy/cloudemu/v2/server/aws"
	computedriver "github.com/stackshy/cloudemu/v2/services/compute/driver"
)

func TestNReviewEU(t *testing.T) {
	ts := newRegionServer(t)
	for _, region := range []string{"us-east-1", "eu-west-1"} {
		c := awss3.NewFromConfig(regionCfg(t, ts.URL, region), func(o *awss3.Options) { o.UsePathStyle = true })
		_, err := c.CreateBucket(t.Context(), &awss3.CreateBucketInput{Bucket: aws.String("legacy-" + region),
			CreateBucketConfiguration: &s3types.CreateBucketConfiguration{LocationConstraint: s3types.BucketLocationConstraintEu}})
		t.Logf("EU from %s: %v", region, err)
	}
}

// The driver of one region without its siblings, as a Go test uses it.
func TestNReviewHandMadeDrivers(t *testing.T) {
	cloud := cloudemu.NewAWS(config.WithRegion("eu-central-1"))
	ts := httptest.NewServer(awsserver.New(awsserver.Drivers{S3: cloud.S3}))
	defer ts.Close()
	c := awss3.NewFromConfig(regionCfg(t, ts.URL, "us-west-2"), func(o *awss3.Options) { o.UsePathStyle = true })
	_, err := c.CreateBucket(t.Context(), &awss3.CreateBucketInput{Bucket: aws.String("hand"),
		CreateBucketConfiguration: &s3types.CreateBucketConfiguration{LocationConstraint: "us-west-2"}})
	t.Logf("hand-made: %v", err)
}

// The Go API: a bucket made by the driver with another region.
func TestNReviewLibraryRegion(t *testing.T) {
	cloud := cloudemu.NewAWS()
	ts := httptest.NewServer(awsserver.New(awsserver.DriversFrom(cloud)))
	defer ts.Close()
	t.Log(cloud.S3.CreateBucketInRegion(t.Context(), "lib", "eu-west-1"))
	for _, r := range []string{"us-east-1", "eu-west-1"} {
		c := awss3.NewFromConfig(regionCfg(t, ts.URL, r), func(o *awss3.Options) { o.UsePathStyle = true })
		h, err := c.HeadBucket(t.Context(), &awss3.HeadBucketInput{Bucket: aws.String("lib")})
		if err != nil {
			t.Logf("%s: %v", r, err)
			continue
		}
		t.Logf("%s: region %s", r, aws.ToString(h.BucketRegion))
	}
}

func TestNReviewASG(t *testing.T) {
	cloud := cloudemu.NewAWS()
	ctx := t.Context()
	_, err := cloud.EC2.CreateAutoScalingGroup(ctx, computedriver.AutoScalingGroupConfig{Name: "g", MinSize: 0, MaxSize: 3, DesiredCapacity: 2,
		InstanceConfig: computedriver.InstanceConfig{ImageID: "ami-1", InstanceType: "t3.micro", DisableAPITermination: true}})
	t.Log(err, cloud.EC2.SetDesiredCapacity(ctx, "g", 1), cloud.EC2.DeleteAutoScalingGroup(ctx, "g", true))
}

// The form boto3 makes with its older signature.
func TestNReviewPostV2(t *testing.T) {
	cloud := cloudemu.NewAWS()
	ts := httptest.NewServer(awsserver.New(awsserver.DriversFrom(cloud)))
	defer ts.Close()
	_ = cloud.S3.CreateBucket(t.Context(), "posts")
	doc := `{"expiration":"` + time.Now().UTC().Add(time.Hour).Format("2006-01-02T15:04:05Z") + `","conditions":[{"bucket":"posts"},{"key":"a"}]}`
	var b bytes.Buffer
	f := multipart.NewWriter(&b)
	for _, kv := range [][2]string{{"key", "a"}, {"AWSAccessKeyId", "test"}, {"policy", base64.StdEncoding.EncodeToString([]byte(doc))}, {"signature", "x"}} {
		_ = f.WriteField(kv[0], kv[1])
	}
	p, _ := f.CreateFormFile("file", "x")
	_, _ = p.Write([]byte("hi"))
	_ = f.Close()
	resp, err := http.Post(ts.URL+"/posts", f.FormDataContentType(), &b)
	if err != nil {
		t.Fatal(err)
	}
	out, _ := io.ReadAll(resp.Body)
	t.Logf("v2 form: %d %s", resp.StatusCode, out)
}
