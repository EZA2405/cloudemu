go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "TestServeEnforceAuth/|TestServeStateRoundTrip//k8s/|TestServeStateRoundTrip//openshift/|TestCLI/CL2|TestRestoreRejectsInconsistentBundle" ./cmd/cloudemu
