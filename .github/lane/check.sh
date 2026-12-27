go build ./...
go vet ./internal/monitoring/... ./providers/aws/s3 ./providers/aws/lambda ./providers/aws/cloudwatch ./server ./server/aws/ecr ./server/kubernetes ./server/wire/awsrestxml
golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr2 ./internal/monitoring/... ./providers/aws/s3 ./providers/aws/lambda ./server ./server/aws/ecr ./server/kubernetes ./server/wire/awsrestxml
test -z "$(gofmt -l server providers contrib internal)"
(cd contrib/server && go build ./... && go vet ./... && go test -count=1 ./...)
(cd contrib/realengine && go build ./... && go vet ./... && go test -count=1 -timeout 30m ./...)
