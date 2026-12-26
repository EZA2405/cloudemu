go vet ./server/... ./internal/sdkconfig
go test -count=1 ./internal/sdkconfig ./server/azure ./server/azure/... ./server/wire/azurearm/... ./server
