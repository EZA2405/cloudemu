go test -race -count=1 ./providers/aws/dynamodb ./providers/aws/eks ./providers/aws/kmscrypto ./providers/aws/sagemaker
go test -count=1 ./internal/archguard
go test -count=1 -run TestSDK ./server/aws/sagemaker
