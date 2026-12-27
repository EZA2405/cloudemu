go test -count=1 ./internal/archguard/... ./internal/servetest/... ./internal/interceptgen
go test -count=1 ./persist -run TestGuard
golangci-lint run --timeout=9m --new-from-rev=5e499e703 ./internal/servetest/... ./internal/archguard/...
go vet ./internal/servetest
