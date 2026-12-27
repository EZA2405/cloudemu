set -e
root=$(pwd)
mkdir -p /tmp/m; cat > /tmp/m/main.go <<'GOEOF'
package main

import (
	"bytes"
	"crypto/tls"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"regexp"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

var hc = &http.Client{Transport: &http.Transport{TLSClientConfig: &tls.Config{InsecureSkipVerify: true}, MaxIdleConnsPerHost: 64}, Timeout: 5 * time.Minute}

func do(method, u, ct string, body []byte) (int, []byte, http.Header, error) {
	r, _ := http.NewRequest(method, u, bytes.NewReader(body))
	r.Header.Set("Authorization", "Bearer x")
	if ct != "" {
		r.Header.Set("Content-Type", ct)
	}
	res, err := hc.Do(r)
	if err != nil {
		return 0, nil, nil, err
	}
	defer res.Body.Close()
	b, err := io.ReadAll(res.Body)
	return res.StatusCode, b, res.Header, err
}

type srv struct{ aws, az string; cmd *exec.Cmd }

func start(bin string, base int) *srv {
	p := func(i int) string { return fmt.Sprint(base + i) }
	c := exec.Command(bin, "serve", "--providers", "aws,azure", "--aws-port", p(0), "--azure-port", p(1), "--k8s-port", p(2))
	f, _ := os.Create(fmt.Sprintf("/tmp/serve-%d.log", base))
	c.Stdout, c.Stderr = f, f
	if err := c.Start(); err != nil {
		panic(err)
	}
	s := &srv{"http://127.0.0.1:" + p(0), "https://127.0.0.1:" + p(1), c}
	for i := 0; i < 200; i++ {
		if code, _, _, err := do("GET", s.aws+"/_cloudemu/health", "", nil); err == nil && code == 200 {
			return s
		}
		time.Sleep(100 * time.Millisecond)
	}
	panic("server did not start")
}

func (s *srv) must(what string, code int, b []byte, err error) []byte {
	if err != nil || code/100 != 2 {
		panic(fmt.Sprintf("%s: %d %s %v", what, code, b, err))
	}
	return b
}

func (s *srv) ec2(v string, re string) string {
	q, _ := url.ParseQuery(v)
	q.Set("Version", "2016-11-15")
	r, _ := http.NewRequest("POST", s.aws, strings.NewReader(q.Encode()))
	r.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	r.Header.Set("Authorization", "AWS4-HMAC-SHA256 Credential=AKIDEXAMPLE/20260101/us-east-1/ec2/aws4_request, SignedHeaders=host, Signature=00")
	res, err := hc.Do(r)
	if err != nil {
		panic(err)
	}
	defer res.Body.Close()
	b, _ := io.ReadAll(res.Body)
	s.must(v, res.StatusCode, b, nil)
	if re == "" {
		return ""
	}
	return regexp.MustCompile("<" + re + ">([^<]+)").FindStringSubmatch(string(b))[1]
}

func (s *srv) round(w, i int) {
	v := s.ec2(fmt.Sprintf("Action=CreateVpc&CidrBlock=10.%d.0.0/16", w), "vpcId")
	n := s.ec2(fmt.Sprintf("Action=CreateSubnet&VpcId=%s&CidrBlock=10.%d.0.0/24", v, w), "subnetId")
	s.ec2("Action=DeleteSubnet&SubnetId="+n, "")
	s.ec2("Action=DeleteVpc&VpcId="+v, "")
	g := fmt.Sprintf("%s/subscriptions/00000000-0000-0000-0000-000000000000/resourcegroups/rg-%d-%d", s.az, w, i)
	c, b, _, err := do("PUT", g+"?api-version=2021-04-01", "application/json", []byte(`{"location":"eastus"}`))
	s.must("rg", c, b, err)
	c, b, _, err = do("PUT", g+"/providers/Microsoft.Network/virtualNetworks/vnet?api-version=2023-09-01", "application/json",
		[]byte(`{"location":"eastus","properties":{"addressSpace":{"addressPrefixes":["10.0.0.0/16"]}}}`))
	s.must("vnet", c, b, err)
	c, b, h, err := do("DELETE", g+"?api-version=2021-04-01", "", nil)
	s.must("rgdel", c, b, err)
	if l := h.Get("Location"); l != "" {
		c, b, _, err = do("GET", l, "", nil)
		s.must("poll", c, b, err)
	}
}

func (s *srv) export() ([]byte, time.Duration) {
	t := time.Now()
	c, b, _, err := do("GET", s.aws+"/_cloudemu/snapshot", "", nil)
	s.must("export", c, b, err)
	return b, time.Since(t)
}

func (s *srv) restore(b []byte) time.Duration {
	t := time.Now()
	c, r, _, err := do("POST", s.aws+"/_cloudemu/snapshot", "application/json", b)
	s.must("restore", c, r, err)
	return time.Since(t)
}

func sections(b []byte) string {
	var s struct {
		Providers map[string]struct{ Services map[string]json.RawMessage }
	}
	if err := json.Unmarshal(b, &s); err != nil {
		return err.Error()
	}
	type e struct{ k string; n int }
	var l []e
	for p, ps := range s.Providers {
		for k, v := range ps.Services {
			var c bytes.Buffer
			_ = json.Compact(&c, v)
			l = append(l, e{p + "/" + k, c.Len()})
		}
	}
	sort.Slice(l, func(i, j int) bool { return l[i].n > l[j].n })
	out := ""
	for i := 0; i < 5 && i < len(l); i++ {
		out += fmt.Sprintf(" %s=%d", l[i].k, l[i].n)
	}
	return out
}

func (s *srv) kill() { _ = s.cmd.Process.Kill(); _, _ = s.cmd.Process.Wait() }

func main() {
	bin := os.Args[1]
	a, b := start(bin, 62200), start(bin, 62210)
	defer a.kill()
	defer b.kill()
	done := 0
	for _, n := range []int{0, 100, 200, 300, 1000, 3000, 6000} {
		var next atomic.Int64
		next.Store(int64(done))
		t := time.Now()
		var wg sync.WaitGroup
		for w := range 4 {
			wg.Add(1)
			go func() {
				defer wg.Done()
				for i := int(next.Add(1)); i <= n; i = int(next.Add(1)) {
					a.round(w, i)
				}
			}()
		}
		wg.Wait()
		churn := time.Since(t)
		per := time.Duration(0)
		if n > done {
			per = churn / time.Duration(n-done)
		}
		done = n
		st, te := a.export()
		_, te2 := a.export()
		tr := b.restore(st)
		tr2 := b.restore(st)
		fmt.Printf("rounds=%d round=%v export=%v,%v restore=%v,%v bytes=%d%s\n", n, per.Round(time.Microsecond), te.Round(time.Microsecond), te2.Round(time.Microsecond), tr.Round(time.Microsecond), tr2.Round(time.Microsecond), len(st), sections(st))
	}
	// As J09: exports while 4 workers go on without a stop.
	c := start(bin, 62220)
	defer c.kill()
	var over atomic.Bool
	var rounds atomic.Int64
	var wg sync.WaitGroup
	for w := range 4 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for i := 0; !over.Load(); i++ {
				time.Sleep(5 * time.Millisecond)
				c.round(w, i)
				rounds.Add(1)
			}
		}()
	}
	t := time.Now()
	for i := 1; i <= 1000 && time.Since(t) < 6*time.Minute; i++ {
		var st []byte
		var te time.Duration
		for {
			t0 := time.Now()
			code, body, _, _ := do("GET", c.aws+"/_cloudemu/snapshot", "", nil)
			te = time.Since(t0)
			if code == 200 {
				st = body
				break
			}
			time.Sleep(100 * time.Millisecond)
		}
		if i%100 == 0 || i == 1 {
			fmt.Printf("live snapshot=%d at=%v rounds=%d export=%v bytes=%d restore=%v%s\n", i, time.Since(t).Round(time.Millisecond), rounds.Load(), te.Round(time.Microsecond), len(st), b.restore(st).Round(time.Microsecond), sections(st))
		}
	}
	over.Store(true)
	wg.Wait()
}
GOEOF
cat > /tmp/m/go.mod <<'GOEOF'
module m
go 1.25
GOEOF
(cd /tmp/m && go build -o /tmp/measure .)
for c in 0654787f9; do
  git cat-file -e $c^{commit} || git fetch -q origin $c
  git worktree add -q /tmp/wt-$c $c
  (cd /tmp/wt-$c && go build -o /tmp/ce-$c ./cmd/cloudemu)
  echo "=== $c"; /tmp/measure /tmp/ce-$c
done
