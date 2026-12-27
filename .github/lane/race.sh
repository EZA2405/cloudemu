go test -race -count=1 ./server ./server/aws ./server/serverkit ./providers/aws
go run ./internal/compatgen
git diff --exit-code docs/compat
