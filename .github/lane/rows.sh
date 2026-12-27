go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m ./cmd/cloudemu -run "TestServeAPIVersion|TestServeEnforceAuth/(azure|k8s)|TestServeLatency|TestServeRouter/azure|TestServeScope/azure|TestServeManagementEvents/azure|TestGoldenStateRestores|TestCLI/CL4|TestCLIRestart/az"
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m ./cmd/cloudemu -run "TestServeStateRoundTrip//azure/"
