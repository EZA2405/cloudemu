go build ./...
go test -count=1 ./internal/archguard ./internal/servetest/runcheck
go generate .
git status --short
go vet ./cmd/cloudemu
