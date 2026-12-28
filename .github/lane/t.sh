go test -race -count=1 ./providers/azure/ai ./providers/azure/search ./providers/azure/cache ./providers/azure/notificationhubs ./providers/azure/sql
go test -count=1 ./internal/archguard
golangci-lint run --timeout=9m --new-from-rev=HEAD~1 ./providers/azure/... ./server/azure/... ./internal/archguard
