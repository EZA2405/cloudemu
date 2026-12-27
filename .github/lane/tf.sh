go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=tofu go test -count=1 -timeout 50m -v -run 'TestTerraformLifecycle/.*(core|snapshot)' . | grep -E '^ *(---|ok|FAIL)'
