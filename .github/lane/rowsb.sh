go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu
set +e; r=0
go test -count=1 -timeout 40m ./cmd/cloudemu -run 'TestServeWireErrors/|TestServeInject/|TestGuard' || r=1
which az && { CLOUDEMU_REQUIRE_TOOLS=az go test -count=1 -v ./cmd/cloudemu -run 'TestCLI/CL4/' || r=1; }
exit $r
