set -x
r=0
go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
export CLOUDEMU_BIN=/tmp/cloudemu
go test -count=1 -v -run '(?i)databricks|TestServeScope/^azure$|TestServeStateRoundTrip//azure/databricks|TestGoldenStateRestores' ./cmd/cloudemu > /tmp/rows.txt 2>&1 || r=1
grep -E '^ *--- (PASS|FAIL|SKIP).*(databricks|TestGolden|Scope)|^(ok|FAIL)|known gap' /tmp/rows.txt | cut -c1-220
[ $r = 0 ] || tail -80 /tmp/rows.txt
[ $r = 0 ] || exit 1
set -ex
go generate ./...
test -z "$(git status --short)" || { git status --short; git diff | head -60; exit 1; }
go run ./internal/compatgen
test -z "$(git status --short docs/compat)"
