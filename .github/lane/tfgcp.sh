sed -i 's/^func (s \*Server) ServeHTTP(/func (s *Server) serveCounted(/' server/server.go
cat > server/count501.go <<'G'
package server

import (
	"bufio"
	"fmt"
	"net"
	"net/http"
	"os"
)

type rec501 struct {
	http.ResponseWriter
	code int
}

func (r *rec501) WriteHeader(c int) {
	if r.code == 0 {
		r.code = c
	}
	r.ResponseWriter.WriteHeader(c)
}
func (r *rec501) Flush() {
	if f, ok := r.ResponseWriter.(http.Flusher); ok {
		f.Flush()
	}
}
func (r *rec501) Hijack() (net.Conn, *bufio.ReadWriter, error) {
	return http.NewResponseController(r.ResponseWriter).Hijack()
}
func (r *rec501) Unwrap() http.ResponseWriter { return r.ResponseWriter }

func (s *Server) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	m, h, u, a := r.Method, r.Host, r.URL.String(), r.UserAgent()
	rw := &rec501{ResponseWriter: w}
	s.serveCounted(rw, r)
	if rw.code == http.StatusNotImplemented {
		f, err := os.OpenFile("/tmp/501.log", os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o666)
		if err == nil {
			fmt.Fprintf(f, "%s\t%s\t%s\t%s\n", m, h, u, a)
			f.Close()
		}
	}
}
G
touch /tmp/501.log
go build -o /tmp/cloudemu ./cmd/cloudemu
rc=0
for leg in gcp oci; do (cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=$leg go test -count=1 -v -parallel 4 -timeout 50m . > /tmp/tf-$leg.txt 2>&1) || rc=1; grep -E "^ *--- |^ok|^FAIL" /tmp/tf-$leg.txt | head -300; grep -B2 -A12 "Error:" /tmp/tf-$leg.txt | head -60 || true; done
echo "== 501 log"; sort /tmp/501.log | uniq -c | cut -c1-330 | head -400
exit $rc
