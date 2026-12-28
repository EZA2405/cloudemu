go build ./... && echo built
go generate . > /dev/null 2>&1; go run ./internal/compatgen > /tmp/cg.log 2>&1; echo compatgen exit $?
for m in . $(find contrib -name go.mod -exec dirname {} +); do (cd $m && go mod tidy >/dev/null 2>&1); done; git diff --stat; git diff --quiet && echo tree unchanged
go test -count=1 -race -timeout 40m ./providers/aws/cloudwatch ./server/aws/cloudwatch ./providers/aws/eventbridge ./server/aws/eventbridge ./providers/aws/route53 ./server/aws/route53 ./providers/aws/dynamodb ./server/aws/dynamodb
go test -count=1 -race -run Refusals ./server/aws
go test -count=1 -timeout 30m . ./server/aws ./providers/aws ./internal/archguard ./persist
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71 ./providers/aws/... ./server/aws/... ./services/... ./internal/...
