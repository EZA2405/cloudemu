go run ./internal/compatgen
git diff --exit-code -- docs/compat
go vet ./...
golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./providers/... ./server/... ./services/... ./internal/... ./seed ./cmd/cloudemu
test -z "$(gofmt -l providers server services internal cmd seed)"
go generate . && git diff --exit-code -- docs/coverage providers services
