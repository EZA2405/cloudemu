docker build -t cloudemu:ci .
CLOUDEMU_IMAGE=cloudemu:ci go test -count=1 -v -run "TestServeEnforceAuth/openshift/|TestServeStateRoundTrip//k8s/openshift|TestServeStateRoundTrip//openshift/" ./cmd/cloudemu
