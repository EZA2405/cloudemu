go vet ./server/aws/... ./server/wire/... ./cmd/cloudemu
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
go test -count=1 ./server/aws ./server/aws/emr ./server/aws/resourcegroupstaggingapi ./providers/aws/emr
