golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./server/... ./seed ./providers/openshift/... ./cmd/cloudemu ./services/ocm/... ./internal/archguard
test -z "$(gofmt -l server seed providers/openshift cmd services/ocm internal/archguard)"
go run ./internal/compatgen
git diff --exit-code docs/compat
go generate . && git diff --exit-code -- docs/coverage providers services
go vet ./...
