golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./services/synapse/... ./providers/azure/synapse/... ./server/azure/synapse/... ./providers/azure ./persist ./cmd/cloudemu
go test -race -count=1 ./providers/azure/synapse ./server/azure/synapse
