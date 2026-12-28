set +e
bad=0
git stash -q 2>/dev/null
T=$(git rev-parse HEAD); base=$(git merge-base HEAD origin/arch/pr3)
for c in $(git rev-list --reverse $base..$T --grep='^Plan-Item:' | awk 'NR>=3'); do
  git checkout -q -f $c; echo "=== $(git log -1 --format='%h %s')"
  go build ./... || bad=1
  P=$(git diff --name-only $c~1 $c -- '*.go' | grep -v '^contrib/' | xargs -n1 dirname | sort -u | while read d; do ls $d/*.go >/dev/null 2>&1 && echo ./$d; done)
  go vet $P || bad=1
  go run ./internal/interceptgen >/dev/null; go run ./internal/clonegen >/dev/null; go run ./internal/coveragegen >/dev/null
  go test -count=1 $P 2>&1 | grep -v '^ok\|no test files' | cut -c1-400; [ ${PIPESTATUS[0]} = 0 ] || bad=1
  git diff --stat; git diff --quiet || bad=1; git checkout -q -f .
  go test -count=1 ./internal/archguard/... ./persist ./internal/coveragegen ./internal/servetest/... ./providers ./server/wire/gcprest ./server/wire/ocirest 2>&1 | grep -v '^ok\|no test files' | cut -c1-500
  [ ${PIPESTATUS[0]} = 0 ] || bad=1
done
go run ./internal/compatgen >/tmp/c.log 2>&1; echo "compatgen rc=$?"; git status --short | head
echo "bad=$bad"; exit $bad
