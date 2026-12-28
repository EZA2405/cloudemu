golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./internal/gcsobject/... ./providers/gcp/... ./server/gcp/... ./services/eventbus/... ./server/azure ./providers
go test -race -count=1 ./providers/gcp/cloudfunctions ./server/gcp/cloudfunctions ./server/gcp/gcs
