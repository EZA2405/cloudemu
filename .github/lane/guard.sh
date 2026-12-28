go build ./... && go vet ./server/... ./cmd/... ./internal/... && go test -count=1 ./internal/archguard ./internal/coveragegen ./internal/interceptgen ./internal/servetest/... ./server/serverkit
