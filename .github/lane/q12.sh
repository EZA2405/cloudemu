set -x
go build ./... || exit 1
go test -count=1 -run TestGuard ./internal/archguard/... ./persist || exit 1
go test -count=1 ./internal/armtemplate ./providers/gcp/iam ./server/gcp/iam ./providers/aws ./providers/azure ./providers/gcp || exit 1
go test -count=1 -run TestErrorsGolden ./server/serverkit/...
