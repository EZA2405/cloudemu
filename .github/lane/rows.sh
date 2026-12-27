go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "TestServeEnforceAuth/openshift/|TestServeStateRoundTrip//k8s/openshift" ./cmd/cloudemu
