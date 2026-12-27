go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m ./cmd/cloudemu -run "TestServeAPIVersion|TestServeEnforceAuth/azure|TestServeLatency|TestServeRouter/azure|TestServeScope/azure|TestServeManagementEvents/azure|TestServeStateRoundTrip//azure/|TestServeWireErrors/azure|TestCLI/CL4|TestGolden|TestServeContainer|TestServeWrite"
