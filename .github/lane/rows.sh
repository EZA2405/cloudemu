go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 40m -run 'TestServeContainers|TestServeStateRoundTrip|TestServeEnforceAuth|TestServeLoad|TestCLINet|Scope|Golden' ./cmd/cloudemu
