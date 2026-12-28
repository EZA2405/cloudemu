go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run "TestServeAPIVersion/|TestServeEnforceAuth/k8s/auth/aks-|TestServeStateRoundTrip//azure" ./cmd/cloudemu
TF_LEG=azure CLOUDEMU_BIN=/tmp/cloudemu go -C contrib/terraform test -count=1 -run "TestTerraformLifecycle" .
