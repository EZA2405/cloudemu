go build ./...
test -z "$(gofmt -l cmd internal server)"
go vet ./cmd/... ./internal/... ./server/serverkit
golangci-lint run --timeout=9m --new-from-rev=5e499e703 ./cmd/cloudemu/... ./internal/... ./server ./server/serverkit
