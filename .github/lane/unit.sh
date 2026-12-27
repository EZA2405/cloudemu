go build ./...
go test -count=1 ./providers/azure/... ./internal/containers ./services/scope ./services/managementlocks/... ./services/resourcegroups/... ./persist
go test -count=1 -run "TestAzure" .
go test -race -count=1 ./internal/containers ./providers/azure ./providers/azure/resourcegroups ./server/azure/resourcegroups
