true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'DynamoDBLegacyRefusals' ./server/aws -update-refusals
go test -count=1 -run 'DynamoDBLegacyRefusals' ./server/aws
for s in dynamodb; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
