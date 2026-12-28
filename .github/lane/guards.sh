golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./internal/archguard/... ./internal/servetest/... ./cmd/cloudemu/...
go vet ./internal/archguard/... ./internal/servetest/... ./cmd/cloudemu/ ./persist/
go build ./...
go test -count=1 ./internal/archguard/... ./internal/servetest
go test -count=1 ./persist
go test -race -count=1 -run 'KeyPaths|Shift|Contains' ./internal/servetest
go test -race -count=1 -run 'FakeCommands|ExactCommands' ./internal/archguard
