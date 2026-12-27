go test -count=1 ./internal/sdkconfig ./server/azure/... ./server/wire/azurearm/... ./server ./server/serverkit .
go test -race -count=1 ./server ./server/azure
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
