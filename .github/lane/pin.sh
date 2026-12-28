true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'TestDynamoDBLegacyRefusals' ./server/aws -update-refusals
go test -count=1 -run 'TestDynamoDBLegacyRefusals' ./server/aws
for s in dynamodb; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
