RACE=-race; export GOCACHE=$HOME/expcache; mkdir -p $GOCACHE; unset GOFLAGS; R=${RACE:-}
T() { local n="$1"; shift; local t=$SECONDS rc=0; "$@" > /tmp/o.log 2>&1 || rc=$?; echo "TIME $((SECONDS-t))s rc=$rc $n cache=$(du -sm $GOCACHE | cut -f1)MB"; [ $rc = 0 ] || tail -5 /tmp/o.log | cut -c1-300; }
go mod download
libs="$(go list -deps -test -f '{{if not (or .Standard .ForTest)}}{{with .Module}}{{if not .Main}}{{$.ImportPath}}{{end}}{{end}}{{end}}' ./...)"; echo "TIME libs $(echo "$libs" | wc -l) first $(echo "$libs" | head -1)"
T "build all" go build $R ./...
T "build libs" go build $R $libs
T "vet libs" go vet $R $libs
T "pack" bash -c "tar -C $HOME -c expcache | zstd -q -T0 -3 -o /tmp/c.tzst"; echo "TIME packed $(du -m /tmp/c.tzst | cut -f1)MB"
export CLOUDEMU_SERVE=guards
if [ -z "$R" ]; then
heavy="internal/servetest server internal/archguard cmd/cloudemu internal/coveragegen server/serverkit server/aws/cloudwatchlogs providers/aws/sns providers/aws/eks persist internal/interceptgen server/azure"
S() { go list ./... | awk -v s="$1" -v t="$2" -v heavy="$heavy" '
            BEGIN { n = split(heavy, h, " "); for (i = 1; i <= n; i++) slot["github.com/stackshy/cloudemu/v2/" h[i]] = (i - 1) % t + 1 }
            { if ($0 in slot) { if (slot[$0] == s) print; next } ; k++; if ((k - 1) % t + 1 == s) print }'; }
for n in 1 2; do
rm -rf $GOCACHE; tar -C $HOME -x --zstd -f /tmp/c.tzst; T "shard $n of 6 after the shared cache" go test -count=1 -vet=all -ldflags=-w -coverprofile=/tmp/c$n.out $(S $n 6)
done
T "shard 2 again" go test -count=1 -vet=all -ldflags=-w -coverprofile=/tmp/c$n.out $(S 2 6)
else
T "race subset compile" go test -race -count=1 -exec true ./features/chaos/... ./features/intercept/... ./internal/servetest/... ./internal/archguard ./providers/aws/bedrock/... ./server/aws/bedrock/...
fi
