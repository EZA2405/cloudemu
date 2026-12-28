go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m ./cmd/cloudemu -run "TestCLI/CL4|TestServeEnforceAuth/azure/auth/|TestServeScope/azure/scope/(queue|table)-sas-out-of-scope"
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m ./cmd/cloudemu -run "TestServeStateRoundTrip//azure/(acr|storage|blob)"
