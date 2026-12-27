go test -count=1 -timeout=40m $(git diff --name-only 74be9d442308aab830f7eb4f85d2ade11525988c -- "providers/*.go" "server/*.go" "services/*.go" "features/*.go" "internal/*.go" | grep -v testdata | xargs -n1 dirname | sort -u | sed "s#^#./#")
go test -race -count=1 ./features/intercept/... ./services/operations/... ./server/azure ./server/azure/kusto ./server/azure/iothub ./providers/azure/iothub
