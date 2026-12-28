go generate . > /tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
go build ./... && echo built; go vet  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./providers/aws/dynamodb/... ./server/aws/dynamodb/... ./providers/aws/route53/... ./server/aws/route53/... ./providers/aws/ecr/... ./server/aws/ecr/... ./providers/aws/rds/... ./server/aws/rds/... ./services/database/... ./services/dns/... ./services/relationaldb/... ./services/monitoring/... ./server/aws ./providers/aws
go test -count=1 -run . ./internal/archguard -update > /tmp/ag.log 2>&1
go run ./internal/compatgen > /tmp/cg.log 2>&1; echo compatgen exit $?; tail -3 /tmp/cg.log
echo @@PATCH; git diff -- '*_gen.go' docs/coverage docs/compat internal/archguard/testdata; echo @@PATCHEND
go test -count=1 -race -timeout 40m  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./providers/aws/dynamodb/... ./server/aws/dynamodb/... ./providers/aws/route53/... ./server/aws/route53/... ./providers/aws/ecr/... ./server/aws/ecr/... ./providers/aws/rds/... ./server/aws/rds/... ./services/database/... ./services/dns/... ./services/relationaldb/... ./services/monitoring/...
go test -count=1 -timeout 30m . ./providers/aws ./server/aws ./server/wire/... ./internal/archguard ./persist
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./providers/aws/dynamodb/... ./server/aws/dynamodb/... ./providers/aws/route53/... ./server/aws/route53/... ./providers/aws/ecr/... ./server/aws/ecr/... ./providers/aws/rds/... ./server/aws/rds/... ./services/database/... ./services/dns/... ./services/relationaldb/... ./services/monitoring/... ./server/aws
go test -count=1 -v -run 'TestZZList' ./internal/archguard | grep 'SITE server/aws'
