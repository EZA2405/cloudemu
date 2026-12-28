go test -count=1 ./server/azure ./server/azure/blobstorage/... ./server/azure/tablestorage/... ./server/azure/queue/... ./providers/azure/blobstorage/... ./providers/azure/tablestorage/... ./providers/azure ./services/storage/... ./services/tablestorage/... ./server/wire/... ./internal/coveragegen
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
go run ./internal/compatgen
