go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 20m -run "TestServeStateRoundTrip|OpenShift|HTPasswd|EnforceAuth" ./cmd/cloudemu
cd contrib/terraform && go test -count=1 -timeout 20m -run "TestTerraformLifecycle/basic" .
