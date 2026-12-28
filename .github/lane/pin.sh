true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'TestDynamoDBRefusals|TestEventBridgeRefusals|TestDynamo.*Refusals' ./server/aws -update-refusals
go test -count=1 -run 'TestDynamoDBRefusals|TestEventBridgeRefusals|TestDynamo.*Refusals' ./server/aws
for s in dynamodb eventbridge; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
