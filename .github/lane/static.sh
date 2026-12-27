go build ./...
golangci-lint run --timeout=9m --new-from-rev=5e1f4475467c1b22867660178d93cd50ef989071 ./cmd/cloudemu/... ./internal/servetest/... ./providers/aws/... ./providers/azure/... ./server/... ./services/... .
cd contrib/terraform && golangci-lint run --timeout=9m --new-from-rev=5e1f4475467c1b22867660178d93cd50ef989071 .
go run ./internal/interceptgen && go run ./internal/clonegen && go run ./internal/coveragegen && git diff --exit-code --stat
go vet ./...
go run ./internal/compatgen
git diff --exit-code --stat -- docs
