go build ./... || exit 1
R=0
P="$(cat <<'L'
./providers/azure/mysqlflex ./providers/azure/postgresflex ./providers/azure/sql ./providers/azure/iam ./providers/azure/notificationhubs ./providers/azure/cache ./providers/azure/loganalytics ./providers/azure/acr ./providers/azure/insightscomponents ./providers/azure/cosmospostgresql ./providers/azure/streamanalytics ./providers/azure/appconfiguration ./providers/azure/keyvault ./providers/azure/servicebus ./providers/azure/tablestorage ./providers/azure/insights ./providers/azure/blobstorage ./providers/azure/cosmosdb ./providers/azure/eventgrid ./server/azure/mysqlflex ./server/azure/postgresflex ./server/azure/sql ./server/azure/iam ./server/azure/notificationhubs ./server/azure/cache ./server/azure/loganalytics ./server/azure/acr ./server/azure/appinsights ./server/azure/cosmospostgresql ./server/azure/streamanalytics ./server/azure/appconfiguration ./server/azure/resourcegraph ./server/azure/keyvault ./server/azure/servicebus ./server/azure/tablestorage ./server/azure/monitor ./server/azure/storageaccount ./server/azure/queue ./server/azure/blobstorage ./server/azure/cosmosaccount ./server/azure/cosmosdb ./server/azure/eventgrid ./providers/azure ./server/azure ./internal/archguard ./server/wire/azurearm ./persist
L
)"
go vet $P || R=1
go test -race -count=1 $P || R=1
go test -count=1 ./server/wire/... ./services/resourcediscovery ./services/... ./seed/... ./cmd/... || R=1
$(command -v golangci-lint || echo $(go env GOPATH)/bin/golangci-lint) run --timeout=20m --new-from-rev=4aa9dcf71 $P ./services/... || R=1
exit $R
