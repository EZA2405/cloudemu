true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'TestECRRefusals' ./server/aws -update-refusals
go test -count=1 -run 'TestECRRefusals' ./server/aws
for s in ecr; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
