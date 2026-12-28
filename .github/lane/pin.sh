go vet ./server/aws
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'TestCloudWatchRefusals' ./server/aws -update-refusals
go test -count=1 -run 'TestCloudWatchRefusals' ./server/aws
for s in cloudwatch; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
