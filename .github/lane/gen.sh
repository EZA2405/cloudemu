go generate ./... && git diff --exit-code -- docs/coverage "*intercept_gen.go"
go run ./internal/compatgen
git diff --exit-code -- docs/compat
