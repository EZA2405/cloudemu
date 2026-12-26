r=0
go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu
go test -count=1 -v -run 'TestServeScope/^azure$|TestServeStateRoundTrip//azure/kusto|TestGoldenStateRestores' ./cmd/cloudemu || r=1
cd contrib/terraform
go test -count=1 -timeout 20m -v -run 'TestTerraformLifecycle/azure-kusto' . || r=1
exit $r
