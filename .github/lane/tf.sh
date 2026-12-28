go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_TF_LEG=azure CLOUDEMU_REQUIRE_TOOLS=tofu
export TF_PLUGIN_CACHE_DIR=/tmp/tfcache; mkdir -p $TF_PLUGIN_CACHE_DIR
cd contrib/terraform
go test -count=1 -parallel 4 -timeout 50m . -run "TestTerraformLifecycle/^azure-conflicts$"
