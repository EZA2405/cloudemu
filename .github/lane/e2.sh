export GOCACHE=$HOME/expcache; mkdir -p $GOCACHE; unset GOFLAGS
s1="$(go list ./... | awk 'NR%6==1')"
T() { local n="$1"; shift; local t=$SECONDS rc=0; "$@" > /tmp/o.log 2>&1 || rc=$?; echo "TIME $((SECONDS-t))s rc=$rc $n compile=$(grep -cE '/compile (.* )?-o' /tmp/o.log) vet=$(grep -cE '/vet .*vet.cfg' /tmp/o.log) link=$(grep -cE '/link (.* )?-o' /tmp/o.log) cache=$(du -sm $GOCACHE | cut -f1)MB"; [ $rc = 0 ] || tail -5 /tmp/o.log; }
P() { for k in a d; do echo "  -$k files: $(find $GOCACHE -name "*-$k" | wc -l) $(find $GOCACHE -name "*-$k" -size +20M | wc -l) over 20M"; done; }
go mod download
export GOFLAGS="-gcflags=all=-dwarf=false"
T "nodwarf: test -vet=all cover, cold" go test -x -count=1 -vet=all -ldflags=-w -exec true -coverprofile=/tmp/c.out $s1; P
T "again" go test -x -count=1 -vet=all -ldflags=-w -exec true -coverprofile=/tmp/c.out $s1
T "real" env CLOUDEMU_SERVE=guards go test -count=1 -vet=all -ldflags=-w -coverprofile=/tmp/c.out $s1
T "pack" bash -c "tar -C $HOME -c expcache | zstd -q -T0 -3 -o /tmp/c.tzst"; ls -la /tmp/c.tzst
T "ext only" bash -c "go list -deps -test -f '{{if not .Standard}}{{if not .Module.Main}}{{.ImportPath}}{{end}}{{end}}' ./... 2>/dev/null | sort -u | xargs go build"; P
T "pack2" bash -c "tar -C $HOME -c expcache | zstd -q -T0 -3 -o /tmp/c.tzst"; ls -la /tmp/c.tzst
