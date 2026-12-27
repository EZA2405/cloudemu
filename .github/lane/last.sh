golangci-lint run --timeout=9m --new-from-rev=006387ed9 ./providers/azure/... ./server/azure/... ./internal/containers/... ./services/... .
go build ./...
go test -count=1 ./providers/azure/... ./internal/containers ./server/azure ./server/azure/vnet ./server/azure/resourcegroups .
go test -race -count=1 ./internal/containers ./providers/azure/vnet ./providers/azure/resourcegroups
