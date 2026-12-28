go vet ./internal/... ./cmd/cloudemu
go test -count=1 ./internal/archguard ./internal/servetest/runcheck
CLOUDEMU_SERVE=guards go test -count=1 ./internal/servetest ./cmd/cloudemu
golangci-lint run --timeout=20m --new-from-rev=origin/development ./internal/... ./cmd/cloudemu/...
