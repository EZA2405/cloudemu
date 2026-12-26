cd contrib/terraform
export CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=azure
go test -count=1 -parallel 4 -timeout 30m -run 'TestTerraformLifecycle/^databricks-(uc|scim|pipelines|core)|TestGuard' .
