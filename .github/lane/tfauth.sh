go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=tofu go test -count=1 -timeout 20m -run 'TestTerraformLifecycle/^(azure-core-enforce-auth)$/' .
