cd contrib/terraform
CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=azure go test -count=1 -v -parallel 4 -timeout 30m -run 'TestTerraformLifecycle/^databricks-files|TestGuard' .
