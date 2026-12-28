true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'TestDynamoDBTableRefusals|TestRoute53Refusals' ./server/aws -update-refusals
go test -count=1 -run 'TestDynamoDBTableRefusals|TestRoute53Refusals' ./server/aws
for s in dynamodb_tables route53; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
