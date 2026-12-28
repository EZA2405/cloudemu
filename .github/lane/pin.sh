true
mkdir -p server/aws/testdata/refusals; go test -count=1 -run 'Route53Refusals' ./server/aws -update-refusals
go test -count=1 -run 'Route53Refusals' ./server/aws
for s in route53; do echo "@@FILE $s"; cat server/aws/testdata/refusals/$s.golden; done; echo @@FILEEND
