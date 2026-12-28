go generate ./...
git diff --exit-code --stat
go run ./internal/compatgen
git diff --exit-code --stat -- docs/compat
