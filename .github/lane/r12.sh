set -x
r=0
go build ./... || exit 1
go test -count=1 ./providers/aws/appflow ./server/aws/appflow ./providers/aws/apprunner ./server/aws/apprunner ./providers/aws/athena ./server/aws/athena ./providers/aws/cloudtrail ./server/aws/cloudtrail ./providers/aws/glue ./server/aws/glue ./providers/aws/grafana ./server/aws/grafana ./providers/aws/kafka ./server/aws/kafka ./providers/aws/kendra ./server/aws/kendra ./providers/aws/kinesis ./server/aws/kinesis ./providers/aws/networkfirewall ./server/aws/networkfirewall ./providers/aws/sagemaker ./server/aws/sagemaker ./providers/aws/sesv2 ./server/aws/sesv2 ./providers/aws/sfn ./server/aws/sfn  ./providers/aws ./server/aws || r=1
go vet ./providers/aws/appflow ./server/aws/appflow ./providers/aws/apprunner ./server/aws/apprunner ./providers/aws/athena ./server/aws/athena ./providers/aws/cloudtrail ./server/aws/cloudtrail ./providers/aws/glue ./server/aws/glue ./providers/aws/grafana ./server/aws/grafana ./providers/aws/kafka ./server/aws/kafka ./providers/aws/kendra ./server/aws/kendra ./providers/aws/kinesis ./server/aws/kinesis ./providers/aws/networkfirewall ./server/aws/networkfirewall ./providers/aws/sagemaker ./server/aws/sagemaker ./providers/aws/sesv2 ./server/aws/sesv2 ./providers/aws/sfn ./server/aws/sfn  ./cmd/cloudemu || r=1
go test -count=1 -run TestGuard ./internal/archguard/... ./persist || r=1
go test -count=1 -run TestErrorsGolden ./server/serverkit/... || r=1
exit $r
