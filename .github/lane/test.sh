go build ./... || exit 1
R=0
go vet ./server/aws/s3 ./providers/aws/s3 ./server/aws ./internal/drivertest || R=1
go test -race -count=1 ./server/aws/s3 ./providers/aws/s3 || R=1
go test -count=1 -timeout 30m ./internal/archguard ./persist ./seed ./providers/aws ./services/storage/... ./server/wire/... || R=1
go test -count=1 -timeout 30m ./server/aws -skip TestRefusalsGolden || R=1
$(command -v golangci-lint || echo $(go env GOPATH)/bin/golangci-lint) run --timeout=20m --max-same-issues=0 --new-from-rev=4aa9dcf71 ./server/aws/s3 ./providers/aws/s3 ./server/aws || R=1
exit $R
