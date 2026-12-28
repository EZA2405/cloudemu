go build ./...
go test -count=1 ./server/wire/... ./server/azure ./server/azure/blobstorage ./server/azure/queue ./server/azure/tablestorage ./providers/azure/blobstorage
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
go test -race -count=1 ./server/azure ./server/wire/azurestorage
