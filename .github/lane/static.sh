go build ./...
go vet ./internal/monitoring/... ./providers/aws/s3 ./providers/aws/lambda ./providers/aws/cloudwatch ./server ./server/aws/ecr ./server/kubernetes ./server/wire/awsrestxml
golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr2 ./internal/monitoring/... ./providers/aws/s3 ./providers/aws/lambda ./server ./server/aws/ecr ./server/kubernetes ./server/wire/awsrestxml
golangci-lint run --timeout=9m --new-from-rev=origin/development ./internal/monitoring/... ./providers/aws/s3 ./server ./server/aws/ecr ./server/kubernetes ./server/wire/awsrestxml
(cd contrib/server && golangci-lint run --timeout=9m --new-from-rev=origin/development ./...)
test -z "$(gofmt -l server providers contrib internal)"
