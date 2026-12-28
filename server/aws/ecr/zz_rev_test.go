package ecr_test

import (
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/stackshy/cloudemu/v2"
	awsserver "github.com/stackshy/cloudemu/v2/server/aws"
)

func TestRevBadToken(t *testing.T) {
	p := cloudemu.NewAWS()
	ts := httptest.NewServer(awsserver.New(awsserver.Drivers{ECR: p.ECR, ECS: p.ECS}))
	defer ts.Close()
	for _, x := range [][2]string{
		{"AmazonEC2ContainerRegistry_V20150921.DescribeRepositories", `{"nextToken":"eyJvZmZzZXQiOi0xfQ=="}`},
		{"AmazonEC2ContainerServiceV20141113.ListClusters", `{"nextToken":"eyJvZmZzZXQiOi0xfQ=="}`},
	} {
		req, _ := http.NewRequest("POST", ts.URL, strings.NewReader(x[1]))
		req.Header.Set("X-Amz-Target", x[0])
		req.Header.Set("Content-Type", "application/x-amz-json-1.1")
		r, err := http.DefaultClient.Do(req)
		if err != nil {
			t.Fatal(err)
		}
		b, _ := io.ReadAll(r.Body)
		t.Logf("%d %s", r.StatusCode, b)
	}
}
