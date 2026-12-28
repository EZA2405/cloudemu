go vet ./server/aws
go test -count=1 -run 'TestCloudWatchRefusals' ./server/aws -update-refusals
echo @@GOLDEN; for s in cloudwatch; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@GOLDENEND
