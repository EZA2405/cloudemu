go build ./...
test -z "$(gofmt -l providers server internal services)"
go run ./internal/interceptgen
git diff --exit-code
go test -count=1 ./internal/archguard
go test -count=1 ./persist -run TestGuard
go test -count=1 -run 'TestUnlockEffectsSDK' ./server/aws/rds ./server/aws/dynamodb ./server/aws/sqs ./server/aws/s3 ./server/aws/ssm ./server/aws/glue ./server/aws/cloudwatchlogs
