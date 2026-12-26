go test -count=1 ./server/azure/blobstorage ./server/azure/kusto ./server/azure/servicebus
go test -count=1 -run TestDataPlaneIsARegularTarget ./cmd/cloudemu
