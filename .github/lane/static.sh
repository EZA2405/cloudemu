golangci-lint run --timeout=9m --new-from-rev=arch/P3-kube-31 ./server/serverkit ./providers/... ./internal/... ./cmd/cloudemu
test -z "$(gofmt -l providers server internal cmd)"
go generate . && git diff --exit-code -- docs/coverage providers services
go vet ./...
