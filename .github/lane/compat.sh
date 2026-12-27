go run ./internal/compatgen
git diff --exit-code -- docs/compat
go generate ./...
git diff --stat
git diff server | head -60
