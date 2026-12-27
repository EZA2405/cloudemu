go build ./...
go test -count=1 ./internal/archguard/... ./server/azure
go test -count=1 ./persist -run TestGuard
golangci-lint run --timeout=9m --new-from-rev=149507cf3 . ./server/...
test -z "$(gofmt -l server internal/sdkconfig cloudemu_test.go)"
go run ./internal/compatgen
git diff --exit-code docs/compat
