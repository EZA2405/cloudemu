set -e
mkdir -p /tmp/prof
cat > cmd/cloudemu/zz_prof.go <<'GO'
package main

import (
	"fmt"
	"os"
	"path/filepath"
	"runtime/pprof"
	"time"
)

func init() {
	if _, err := os.Stat("/tmp/prof"); err != nil || len(os.Args) < 2 || (os.Args[1] != "serve" && filepath.Base(os.Args[0]) != "cloudemu.test") {
		return
	}
	go func() {
		for i := 0; ; i++ {
			base := fmt.Sprintf("/tmp/prof/%s-%d", filepath.Base(os.Args[0]), os.Getpid())
			f, _ := os.Create(fmt.Sprintf("%s-%03d.cpu", base, i))
			_ = pprof.StartCPUProfile(f)
			time.Sleep(15 * time.Second)
			pprof.StopCPUProfile()
			_ = f.Close()
			h, _ := os.Create(base + ".heap.tmp")
			_ = pprof.Lookup("allocs").WriteTo(h, 0)
			_ = h.Close()
			_ = os.Rename(base+".heap.tmp", base+".heap")
		}
	}()
}
GO
sed -i 's|^\t\tsecond := servetest.Start(t, servetest.WithLeg(servetest.LegOther), servetest.WithProviders(servetest.AWS, servetest.Azure))|\t\tlast, _ := os.Stat(files[len(files)-1]); t.Logf("PHASE exports done %s, last %d bytes", time.Now().Format(time.TimeOnly), last.Size())\n&|' cmd/cloudemu/persist_consistency_test.go
grep -c "PHASE exports" cmd/cloudemu/persist_consistency_test.go
go build -o /tmp/cloudemu ./cmd/cloudemu
date +%T
rc=0
CLOUDEMU_HEAVY=1 CLOUDEMU_SCALE=1 CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -timeout 25m -run 'TestServeScale/J09' ./cmd/cloudemu > /tmp/j09.log 2>&1 || rc=$?
grep -E "PHASE|^ *---|^ok|FAIL|snapshot [0-9]" /tmp/j09.log || true
date +%T
for h in /tmp/prof/*.heap; do
  b=${h%.heap}
  echo "##### $b CPU cum"; go tool pprof -top -cum -nodecount=90 $b-*.cpu 2>/dev/null | cut -c1-170
  echo "##### $b CPU flat"; go tool pprof -top -nodecount=30 $b-*.cpu 2>/dev/null | cut -c1-170
  echo "##### $b ALLOC cum"; go tool pprof -sample_index=alloc_space -top -cum -nodecount=70 $h 2>/dev/null | cut -c1-170
done
exit $rc
