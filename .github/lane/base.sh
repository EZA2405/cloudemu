git worktree add -q /tmp/base a3767d9cb
cp server/azure/eventgrid_intercept_test.go /tmp/base/server/azure/
cp server/gcp/compute_intercept_test.go /tmp/base/server/gcp/
cd /tmp/base
go test -count=1 ./server/azure -run TestEventGridNamespacesObserveChaos || true
go test -count=1 ./server/gcp -run TestComputeEngineObservesChaos || true
