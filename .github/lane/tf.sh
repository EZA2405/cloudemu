go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=tofu go test -count=1 -v -timeout 50m -run 'TestTerraformLifecycle/.*(databricks|kusto)' .
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 60m -run 'TestGuard|TestGolden|TestServeStateRoundTrip|TestServeScope' ./cmd/cloudemu
