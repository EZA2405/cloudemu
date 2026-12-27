set +e +o pipefail
B=$(git merge-base HEAD origin/arch/pr2)
B=03d5dcd95ae22dadbd574bfe342d0d25615f6f54
pk() { git diff --name-only --diff-filter=d $B -- ':!contrib' ':!docs' ':!.github' | xargs -n1 dirname | sed 's#/testdata.*##' | sort -u | while read -r d; do ls "$d"/*.go >/dev/null 2>&1 && echo "./$d"; done; }
BIG='^\./\.$|^\./cmd/cloudemu$|^\./server/serverkit$|^\./providers$|^\./persist$|^\./internal/archguard'
EXTRA='./server/... ./features/... ./providers/kubernetes/... ./internal/servetest/...'
pk | grep -vE "$BIG" > /tmp/p; wc -l < /tmp/p
{ cat /tmp/p; [ -z "$EXTRA" ] || go list $EXTRA | sed 's#^github.com/stackshy/cloudemu/v2#.#'; if git diff --quiet $B -- server/wire; then :; else go list ./server/azure/... ./server/wire/... | sed 's#^github.com/stackshy/cloudemu/v2#.#'; fi; } | sort -u > /tmp/q; wc -l < /tmp/q
go test -count=1 -timeout=45m $(cat /tmp/q) > /tmp/u.log 2>&1; c=$?; grep -c '^ok' /tmp/u.log; grep -v '^ok\|no test files' /tmp/u.log | cut -c1-400 | head -400; exit $c
