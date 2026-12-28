set -x
r=0
go vet ./providers/aws/acm ./providers/aws/kms ./providers/aws/kinesis ./providers/aws/sfn ./server/aws/kinesis ./server/aws/grafana ./cmd/cloudemu || r=1
go test -race -count=1 ./providers/aws/acm ./providers/aws/kms ./providers/aws/kinesis ./providers/aws/sfn ./server/aws/kinesis ./server/aws/sfn ./server/aws/grafana || r=1
go test -count=1 -run TestGuard ./internal/archguard/... ./persist || r=1
go test -count=1 -run TestErrorsGolden ./server/serverkit/... || r=1
exit $r
