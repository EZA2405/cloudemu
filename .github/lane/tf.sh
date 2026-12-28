set +e; set +o pipefail
cd contrib/terraform && go test -count=1 -timeout 40m -run "TestTerraformLifecycle/azure" . 2>&1 | grep -v 'WARN\|^ *--- PASS\|^=== ' | cut -c1-400 | tail -60
go test -count=1 -run "TestGuard" . 2>&1 | cut -c1-300 | tail -20
true
