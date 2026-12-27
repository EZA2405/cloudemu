cd contrib/terraform && TF_LEG=azure go test -count=1 -timeout 40m . -run "TestTerraformLifecycle/^azure-synapse$"
