docker build -t cloudemu:ci .
CLOUDEMU_IMAGE=cloudemu:ci go test -count=1 -v -run "TestServeEnforceAuth/|TestServeStateRoundTrip//openshift/" ./cmd/cloudemu
