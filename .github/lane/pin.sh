true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'TestCloudWatch' ./server/aws -update-refusals
go test -count=1 -run 'TestCloudWatch' ./server/aws
for s in cloudwatch; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
