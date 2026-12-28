golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./providers/aws/... ./server/aws/kinesis ./services/kinesis/... ./internal/lifecycle/... ./internal/snapshot/... ./internal/archguard/... ./server/serverkit/... ./cmd/cloudemu
go test -race -count=1 ./providers/aws/eventbridge ./providers/aws/kinesis ./server/aws/kinesis ./providers/aws/sfn
go test -count=1 ./internal/archguard ./persist
go run ./internal/clonegen
git diff --stat -- providers/aws/kinesis/clone_gen.go
go run ./internal/compatgen
