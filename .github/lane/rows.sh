r=0
go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu
go test -count=1 -v -run 'TestServeScope/^azure$|TestServeStateRoundTrip//azure/kusto|TestGoldenStateRestores' ./cmd/cloudemu || r=1
go vet ./cmd/cloudemu || r=1
golangci-lint run --timeout=9m --new-from-rev=d134e7a0b ./cmd/cloudemu || r=1
test -z "$(gofmt -l cmd/cloudemu)" || r=1
(cd contrib/terraform; CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=azure go test -count=1 -timeout 20m -v -run 'TestTerraformLifecycle/azure-kusto' .) || r=1
exit $r
