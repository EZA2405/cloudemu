go test -count=1 ./providers/azure ./server/serverkit ./internal/containers
golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./server/serverkit ./providers/... ./internal/... ./cmd/cloudemu
