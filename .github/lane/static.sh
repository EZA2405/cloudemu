set +e +o pipefail
B=091cf14793675e5734601c02bb1e52257c4b51c6
pk() { # packages with a changed go or testdata file against the base
  git diff --name-only --diff-filter=d $B -- ':!contrib' ':!docs' ':!.github' | xargs -n1 dirname | sed 's#/testdata.*##' | sort -u | while read -r d; do ls "$d"/*.go >/dev/null 2>&1 && echo "./$d"; done; }
BIG='^\./\.$|^\./cmd/cloudemu$|^\./server/serverkit$|^\./providers$|^\./persist$|^\./internal/archguard'
export GOLANGCI_LINT_CACHE=/tmp/gl
go build ./... || exit 1
go vet ./... || rc=1
golangci-lint run --timeout=40m --new-from-rev=origin/development ./... || rc=1
test -z "$(git diff --name-only --diff-filter=d $B -- '*.go' | xargs gofmt -l | tee /dev/stderr)" || rc=1
for m in server realengine dockerengine terraform testcontainers; do (cd contrib/$m && go build ./... && go vet ./... && echo "contrib $m ok") || rc=1; done
exit ${rc:-0}
