go test -race -count=1 ./server ./server/kubernetes ./providers/kubernetes
go generate ./... && git diff --exit-code -- docs
go run ./internal/compatgen && git diff --exit-code -- docs/compat
