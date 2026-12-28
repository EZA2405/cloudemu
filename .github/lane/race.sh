go test -race -count=1 -timeout 25m ./server/azure ./server/azure/blobstorage ./server/azure/tablestorage ./server/azure/queue ./server/azure/storageaccount ./server/wire/azurestorage ./providers/azure/blobstorage
go test -count=1 ./server/serverkit ./server ./services/storage/... ./providers/azure/acr
go run ./internal/compatgen
git diff --exit-code docs/compat
