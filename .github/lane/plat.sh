go vet ./internal/platformcheck
go test -count=1 ./internal/platformcheck
golangci-lint run --timeout=9m --new-from-rev=origin/development ./internal/platformcheck/... ./internal/servetest/...
time go run ./internal/platformcheck ./cmd/cloudemu linux/arm64 darwin/amd64 darwin/arm64 windows/amd64 windows/arm64
go test -count=1 ./internal/servetest
