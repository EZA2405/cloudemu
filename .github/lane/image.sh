docker build -t cloudemu:p3 .
CLOUDEMU_IMAGE=cloudemu:p3 go test -count=1 -timeout 40m -run 'TestServeContainers|TestServeStateRoundTrip|TestServeEnforceAuth' ./cmd/cloudemu
