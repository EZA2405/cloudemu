go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 ./cmd/cloudemu -run "TestServeEnforceAuth|TestServeDelivery|TestServeStateRoundTrip"
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_TF_LEG=azure go test -count=1 -timeout 40m -run "TestTerraformLifecycle/.*(azure-cosmosdb|azure-containers-events|azure-core)" .
