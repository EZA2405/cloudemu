r=0
go test -count=1 ./providers/azure ./providers/azure/kusto/... ./server/azure/kusto ./server/azure ./services/kusto/... || r=1
go test -count=1 ./internal/archguard/... ./persist || r=1
go test -race -count=1 ./providers/azure/kusto ./server/azure/kusto || r=1
exit $r
