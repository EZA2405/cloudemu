go vet ./cmd/cloudemu
go run ./internal/compatgen
test -z "$(git status --porcelain docs/compat)"
go test -count=1 ./internal/archguard
test -z "$(gofmt -l server providers compat features cmd internal seed)"
