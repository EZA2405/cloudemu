go generate . > /tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
git diff --stat -- *_gen.go docs; go build ./... && echo built
echo @@PATCH; git diff; echo @@PATCHEND
go test -count=1 -timeout 30m  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./services/monitoring/... ./providers/aws/ecr/... ./server/aws/ecr/... ./services/containerregistry/... ./providers/aws/route53/... ./server/aws/route53/... ./providers/aws/sqs/... ./server/aws/sqs/... ./cmd/cloudemu ./internal/archguard ./persist
go test -count=1 . ./providers/aws ./server/aws
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./services/monitoring/... ./providers/aws/ecr/... ./server/aws/ecr/... ./services/containerregistry/... ./providers/aws/route53/... ./server/aws/route53/... ./providers/aws/sqs/... ./server/aws/sqs/... ./server/aws
go test -count=1 -v -run 'TestZZList' ./internal/archguard | grep 'SITE server/aws'
