export GOFLAGS="-gcflags=all=-dwarf=false"
export GOCACHE=$HOME/expcache; mkdir -p $GOCACHE
T() { local n="$1"; shift; local t=$SECONDS rc=0; "$@" > /tmp/o.log 2>&1 || rc=$?; echo "TIME $((SECONDS-t))s rc=$rc $n cache=$(du -sm $GOCACHE | cut -f1)MB"; [ $rc = 0 ] || tail -5 /tmp/o.log; }
echo "GOFLAGS=$GOFLAGS"; nproc; df -h / | tail -1
pkgs="$(go list ./...)"; s1="$(echo "$pkgs" | awk 'NR%6==1')"
T "mod download" go mod download
T "build all" go build ./...
T "build binary" go build -o /tmp/ce ./cmd/cloudemu
T "vet all" go vet ./...
T "test compile+link all" go test -count=1 -vet=off -ldflags=-w -exec /bin/true -coverprofile=/tmp/c.out $pkgs
for m in contrib/*/go.mod; do d=$(dirname $m); T "contrib $d build vet" bash -c "cd $d && go build ./... && go vet ./..."; T "contrib $d testlink" bash -c "cd $d && go test -count=1 -exec /bin/true ./..."; done
T "relink all, hot" go test -count=1 -vet=off -ldflags=-w -exec /bin/true -coverprofile=/tmp/c.out $pkgs
T "pack" bash -c "tar -C $HOME -c expcache | zstd -q -T0 -3 -o /tmp/c.tzst"; ls -la /tmp/c.tzst
T "unpack" bash -c "mkdir -p /tmp/x && tar --zstd -xf /tmp/c.tzst -C /tmp/x"; rm -rf /tmp/x
T "modcache pack" bash -c "tar -C $HOME/go/pkg -c mod | zstd -q -T0 -3 -o /tmp/m.tzst"; ls -la /tmp/m.tzst
T "shard1 vet hot" go vet $s1
T "shard1 test hot" env CLOUDEMU_SERVE=guards go test -count=1 -vet=off -ldflags=-w -coverprofile=/tmp/c.out $s1
echo '// x
var zzProbe = 1
func zz() int { return zzProbe }' >> providers/aws/sqs/$(ls providers/aws/sqs | grep -v _test | grep go$ | head -1)
T "leaf edit: build all" go build ./...
T "leaf edit: shard1 vet" go vet $s1
T "leaf edit: shard1 test" env CLOUDEMU_SERVE=guards go test -count=1 -vet=off -ldflags=-w -coverprofile=/tmp/c.out $s1
f=$(ls internal/memstore/*.go | grep -v _test | head -1); echo '
var zzProbe = 1
func zz() int { return zzProbe }' >> $f
T "memstore edit: build all" go build ./...
T "memstore edit: shard1 vet" go vet $s1
T "memstore edit: shard1 test" env CLOUDEMU_SERVE=guards go test -count=1 -vet=off -ldflags=-w -coverprofile=/tmp/c.out $s1
