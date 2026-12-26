cd contrib/terraform && TF_LEG=azure go test -count=1 -timeout 25m -v -run 'TestTerraformLifecycle/azure-core' . 2>&1 | grep -E '^ *--- |^(ok|FAIL|panic)'
