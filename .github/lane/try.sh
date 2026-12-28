go generate . > /tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
go build ./... && echo built
echo @@PATCH; git diff; echo @@PATCHEND
go test -count=1  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./providers/aws/rds/... ./server/aws/rds/... ./providers/aws/redshift/... ./server/aws/redshift/... ./providers/aws/secretsmanager/... ./server/aws/secretsmanager/... ./services/relationaldb/... ./services/secrets/... ./providers/aws/ec2 ./providers/aws/elbv2 ./providers/aws/eventbridge ./services/resourcediscovery/... ./cmd/cloudemu
go test -count=1 . ./providers/aws ./server/aws
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./providers/aws/rds/... ./server/aws/rds/... ./providers/aws/redshift/... ./server/aws/redshift/... ./providers/aws/secretsmanager/... ./server/aws/secretsmanager/... ./services/relationaldb/... ./services/secrets/... ./server/aws
go test -count=1 -v -run 'TestZZList' ./internal/archguard | grep 'SITE server/aws'
