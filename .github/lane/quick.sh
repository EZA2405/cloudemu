go build ./...
go test -count=1 ./providers/azure ./providers/azure/resourcegroups ./providers/azure/subscriptions ./server/azure ./server/azure/resourcegroups ./server/azure/subscriptions ./internal/archguard
go test -count=1 -run TestAzure .
golangci-lint run --timeout=9m --new-from-rev=0171cdff7 ./providers/azure ./providers/azure/resourcegroups ./server/azure ./server/azure/subscriptions .
