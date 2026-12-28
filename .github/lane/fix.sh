go vet ./services/cost/explorer ./server/aws/resourcegroupstaggingapi ./providers/aws/cloudfront ./providers/aws/ssm ./server/aws/costexplorer ./server/aws/ssm ./server/aws/cloudfront
go generate ./... > /tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
git diff --exit-code --stat
go test -count=1 -race ./services/cost/explorer ./server/aws/resourcegroupstaggingapi ./providers/aws/cloudfront ./providers/aws/ssm ./server/aws/costexplorer ./server/aws/ssm ./server/aws/cloudfront
go test -count=1 ./server/aws ./internal/archguard
