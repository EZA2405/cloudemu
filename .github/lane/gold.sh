git cat-file -e 4aa9dcf71 2>/dev/null || git fetch -q --depth=1 origin 4aa9dcf71 || git fetch -q --unshallow origin || exit 1
git rev-parse 4aa9dcf71 >/dev/null || exit 1
cp -r server/aws/s3 /tmp/ns; cp -r providers/aws/s3 /tmp/np
rm -rf server/aws/s3 providers/aws/s3
git checkout 4aa9dcf71 -- server/aws/s3 providers/aws/s3 || exit 1
go test -count=1 ./server/aws -run TestRefusalsGolden -update-refusals || exit 1
echo BEGIN-GOLDEN; base64 -w0 server/aws/testdata/refusals/s3.golden; echo; echo END-GOLDEN
rm -rf server/aws/s3 providers/aws/s3; cp -r /tmp/ns server/aws/s3; cp -r /tmp/np providers/aws/s3
go test -count=1 ./server/aws -run TestRefusalsGolden
