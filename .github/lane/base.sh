git worktree add -q /tmp/base a3767d9cb
cp server/azure/eventgrid_intercept_test.go /tmp/base/server/azure/
cd /tmp/base
go test -count=1 ./server/azure -run TestEventGridNamespacesObserveChaos || true
