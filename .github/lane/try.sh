go build ./...
go test -count=1  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./providers/aws/ec2 ./providers/aws/elbv2 ./services/resourcediscovery/... ./cmd/cloudemu
go test -count=1 . ./providers/aws ./server/aws
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71  ./providers/aws/cloudwatch/... ./server/aws/cloudwatch/... ./server/aws
