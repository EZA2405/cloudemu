set +e
go test -count=1 ./server/wire/azurearm -run 'TestFailedPreconditionSitesGolden|TestErrorsGolden' -update
for p in $(go list ./server/azure/... | sed 's|github.com/stackshy/cloudemu/v2|.|'); do [ -f $p/testdata/errors.golden ] && L="$L $p"; done
go test -count=1 $L -run 'TestErrorsGolden' -update
go test -count=1 ./cmd/cloudemu -run 'TestServeWireErrors' -update || true
echo BEGINPATCH
git add -N server cmd
git diff -- '*.golden' | gzip -9 | base64 -w 200
echo ENDPATCH
