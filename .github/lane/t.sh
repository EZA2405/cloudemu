go test -race -count=1 ./providers/gcp/vertexai
go test -count=1 ./internal/archguard
golangci-lint run --timeout=9m --new-from-rev=HEAD~1 ./providers/gcp/... ./providers/oci/... ./server/gcp/... ./internal/archguard ./cmd/cloudemu
