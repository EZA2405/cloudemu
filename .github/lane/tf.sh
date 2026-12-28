cd contrib/terraform && go test -count=1 -timeout 40m -run 'TestGuard|TestTerraformLifecycle/^(gcp-project|gcp-core|oci-core|oci-core-enforce-auth)$' .
