cd contrib/terraform && CLOUDEMU_TF_LEG=azure go test -count=1 -v -timeout 40m -run '^TestTerraformLifecycle$/^(azure-servicebus|databricks-core)$' .
