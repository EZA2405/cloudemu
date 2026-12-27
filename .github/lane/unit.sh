go test -count=1 ./providers/aws/s3 ./providers/azure/cosmosdb ./providers/azure/databricks ./providers/azure/iothub ./server/azure/aad ./server/azure/cosmosaccount ./server/azure/iothub ./server/azure/kusto ./server/azure ./server/aws/s3 ./server/azure/databricks/... ./internal/sdkconfig
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
go test -race -count=1 ./providers/aws/s3 ./providers/azure/cosmosdb ./providers/azure/databricks ./providers/azure/iothub ./server/azure/aad ./server/azure/cosmosaccount ./server/azure/iothub ./server/azure/kusto
