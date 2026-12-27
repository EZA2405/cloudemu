go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=tofu go test -count=1 -v -timeout 40m -run "TestTerraformLifecycle/(gcp-conflicts|azure-cosmosdb|gcp-pubsub)" . 2>&1 | grep -E "^ *--- |^ok|^FAIL|Error"; test ${PIPESTATUS[0]} = 0
