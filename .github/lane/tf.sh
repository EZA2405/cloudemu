go build -o /tmp/cloudemu ./cmd/cloudemu
(cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=azure go test -count=1 -v -timeout 40m -run 'TestTerraformLifecycle/^(azure-containers-events|azure-cosmosdb|azure-kusto|databricks-core)$|TestGuard' . 2>&1) | grep -E "^ *--- |^ok|^FAIL|lifecycle_test.go"
