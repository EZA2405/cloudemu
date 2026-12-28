go build ./...
go vet ./cmd/cloudemu
go test -count=1 -timeout 5m ./server/gcp/gcs ./providers/gcp/gcs ./internal/archguard ./internal/servetest/runcheck
go generate .
test -z "$(git status --short)"
