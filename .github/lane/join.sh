golangci-lint run --timeout=9m --new-from-rev=006387ed9 ./providers/azure/... ./server/azure/... ./internal/containers/... ./services/... . ./cmd/cloudemu ./config ./persist ./seed ./internal/sdkconfig ./internal/coveragegen ./server/serverkit ./server/serveflags
go build ./...
go test -count=1 ./providers/azure/... ./internal/containers ./server/azure ./server/azure/vnet
go test -race -count=1 ./providers/azure/vnet
