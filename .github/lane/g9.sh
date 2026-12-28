set -x
go build ./cmd/cloudemu ./server/... || exit 1
go test -count=1 -run TestGuard ./internal/archguard/... ./persist || exit 1
go test -count=1 ./server/wire/gcprest ./server/aws/kinesis ./server/aws/emr ./server/gcp/bigquery ./server/serverkit || exit 1
go vet ./server/aws/kinesis ./server/aws/emr ./server/gcp/bigquery ./server/aws/ecr ./server/gcp/loadbalancer
