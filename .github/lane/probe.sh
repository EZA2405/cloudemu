go test ./providers/aws -run TestProbe -v -count=1 -timeout 5m
go test ./providers/aws/dynamodb -run TestProbe -v -count=1 -timeout 3m
go test ./server/aws/ecr -run "TestProbe" -v -count=1 -timeout 3m
