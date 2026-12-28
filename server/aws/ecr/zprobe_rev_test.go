package ecr_test

import (
	"crypto/sha256"
	"fmt"
	"io"
	"net/http"
	"strings"
	"testing"

	crdriver "github.com/stackshy/cloudemu/v2/services/containerregistry/driver"
)

func (a *authRegistry) do(t *testing.T, method, url, auth, ct, body string) (*http.Response, string) {
	t.Helper()
	if strings.HasPrefix(url, "/") {
		url = a.url + url
	}
	req, err := http.NewRequestWithContext(t.Context(), method, url, strings.NewReader(body))
	if err != nil {
		t.Fatal(err)
	}
	req.Header.Set("Authorization", auth)
	if ct != "" {
		req.Header.Set("Content-Type", ct)
	}
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		t.Fatal(err)
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(resp.Body)
	return resp, string(b)
}

func TestProbeLimitedPushPull(t *testing.T) {
	reg := newAuthRegistry(t)
	push := reg.login(t, "pusher", "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
		"ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage")
	pull := reg.login(t, "puller", "ecr:BatchCheckLayerAvailability", "ecr:GetDownloadUrlForLayer", "ecr:BatchGetImage")
	if _, err := reg.cloud.ECR.CreateRepository(t.Context(), crdriver.RepositoryConfig{Name: "app"}); err != nil {
		t.Fatal(err)
	}
	want := func(name string, resp *http.Response, body string, code int) {
		t.Helper()
		t.Logf("%s: %d %.200s", name, resp.StatusCode, body)
		if resp.StatusCode != code {
			t.Errorf("%s = %d, want %d: %s", name, resp.StatusCode, code, body)
		}
	}
	blob := func(data string) string {
		dg := fmt.Sprintf("sha256:%x", sha256.Sum256([]byte(data)))
		r, b := reg.do(t, "HEAD", "/v2/app/blobs/"+dg, push, "", "")
		want("HEAD absent blob", r, b, 404)
		r, b = reg.do(t, "POST", "/v2/app/blobs/uploads/", push, "", "")
		want("POST upload", r, b, 202)
		loc := r.Header.Get("Location")
		r, b = reg.do(t, "PATCH", loc, push, "application/octet-stream", data)
		want("PATCH upload", r, b, 202)
		loc = r.Header.Get("Location")
		r, b = reg.do(t, "GET", loc, push, "", "")
		want("GET upload", r, b, 204)
		sep := "?"
		if strings.Contains(loc, "?") {
			sep = "&"
		}
		r, b = reg.do(t, "PUT", loc+sep+"digest="+dg, push, "", "")
		want("PUT upload", r, b, 201)
		return dg
	}
	cfg, layer := blob("{}"), blob("layer")
	const mt = "application/vnd.docker.distribution.manifest.v2+json"
	man := fmt.Sprintf(`{"schemaVersion":2,"mediaType":%q,"config":{"mediaType":"application/vnd.docker.container.image.v1+json","size":2,"digest":%q},"layers":[{"mediaType":"application/vnd.docker.image.rootfs.diff.tar.gzip","size":5,"digest":%q}]}`, mt, cfg, layer)
	r, b := reg.do(t, "PUT", "/v2/app/manifests/v1", push, mt, man)
	want("PUT manifest", r, b, 201)
	r, b = reg.do(t, "HEAD", "/v2/app/manifests/v1", pull, "", "")
	want("HEAD manifest", r, b, 200)
	r, b = reg.do(t, "GET", "/v2/app/manifests/v1", pull, "", "")
	want("GET manifest", r, b, 200)
	r, b = reg.do(t, "GET", "/v2/app/blobs/"+layer, pull, "", "")
	want("GET blob", r, b, 200)
	r, b = reg.do(t, "PUT", "/v2/app/manifests/v2", pull, mt, man)
	want("PUT manifest as puller", r, b, 403)
	r, b = reg.do(t, "GET", "/v2/app/referrers/"+layer, pull, "", "")
	want("GET referrers", r, b, 404)
}
