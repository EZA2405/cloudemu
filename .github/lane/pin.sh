true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'TestEventBridgeRefusals' ./server/aws -update-refusals
go test -count=1 -run 'TestEventBridgeRefusals' ./server/aws
for s in eventbridge; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
