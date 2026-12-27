set -x
r=0
git worktree add -q --detach /tmp/each f64b96fd3
cd /tmp/each
for c in f64b96fd3 61df3f658 4e61aa303 4ad74d953; do
  git checkout -q $c && go build ./... && go test -count=1 ./services/databricks/... ./providers/azure/databricks ./server/azure/databricks/... && go test -count=1 -run '^$' ./cmd/cloudemu ./persist && go test -count=1 ./internal/archguard/... && echo "OK $c" || { echo "BAD $c"; r=1; }
done
exit $r
