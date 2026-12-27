set +e +o pipefail
B=$(git merge-base HEAD origin/arch/pr2)
B=3fec2317f1c8ae92660b87e2d960c22b3463075c
pk() { git diff --name-only --diff-filter=d $B -- ':!contrib' ':!docs' ':!.github' | xargs -n1 dirname | sed 's#/testdata.*##' | sort -u | while read -r d; do ls "$d"/*.go >/dev/null 2>&1 && echo "./$d"; done; }
BIG='^\./\.$|^\./cmd/cloudemu$|^\./server/serverkit$|^\./providers$|^\./persist$|^\./internal/archguard'
EXTRA='./server/azure/... ./services/databricks/... ./providers/azure/databricks/...'
CLOUDEMU_RATCHET_BASE=$B go test -count=1 -timeout=40m ./internal/archguard/... || rc=1
echo RATCHET-DEV; CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 -run Ratchet ./internal/archguard 2>&1 | cut -c1-330 | grep "ratchet_test"; echo RATCHET-END
go test -count=1 -timeout=40m . ./server/serverkit ./providers ./persist || rc=1
go build -o /tmp/cloudemu ./cmd/cloudemu && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=50m ./cmd/cloudemu > /tmp/c.log 2>&1 || rc=1
grep -v SDK /tmp/c.log | cut -c1-400 | tail -150
go generate ./... && go run ./internal/compatgen; x=$?; echo "gen exit $x"; [ $x = 0 ] || rc=1
git status --short | grep -v lane; git diff --exit-code --stat -- . ':!.github' || rc=1
exit ${rc:-0}
