go test -count=1 ./server/gcp/cloudrun
go test -race -count=1 ./server/gcp/cloudrun
golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr2 ./server/gcp/cloudrun
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
