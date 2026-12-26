go test -count=1 ./providers/azure/... ./internal/containers ./services/scope
go test -count=1 -run "TestAzure" .
go test -race -count=1 ./internal/containers ./providers/azure
