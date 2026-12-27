set +e +o pipefail
B=$(git merge-base HEAD origin/arch/pr2)
B=3fec2317f1c8ae92660b87e2d960c22b3463075c
pk() { git diff --name-only --diff-filter=d $B -- ':!contrib' ':!docs' ':!.github' | xargs -n1 dirname | sed 's#/testdata.*##' | sort -u | while read -r d; do ls "$d"/*.go >/dev/null 2>&1 && echo "./$d"; done; }
BIG='^\./\.$|^\./cmd/cloudemu$|^\./server/serverkit$|^\./providers$|^\./persist$|^\./internal/archguard'
EXTRA='./server/... ./features/... ./providers/kubernetes/... ./internal/servetest/...'
export GOLANGCI_LINT_CACHE=/tmp/gl
go build ./... || exit 1
go vet ./... || rc=1
golangci-lint run --timeout=40m --new-from-rev=origin/development ./... || rc=1
test -z "$(git diff --name-only --diff-filter=d $B -- '*.go' | xargs gofmt -l | tee /dev/stderr)" || rc=1
for m in server realengine dockerengine terraform testcontainers; do (cd contrib/$m && go build ./... && go vet ./... && echo "contrib $m ok") || rc=1; done
exit ${rc:-0}
