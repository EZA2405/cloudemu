cd contrib/terraform && CLOUDEMU_TF_LEG=k8s go test -count=1 -v -timeout 60m -run "^TestTerraformLifecycle$" . | grep -E "CHANGED|^(---|FAIL|ok)|--- FAIL"
cd contrib/terraform && CLOUDEMU_TF_LEG=oci go test -count=1 -v -timeout 60m -run "^TestTerraformLifecycle$" . | grep -E "CHANGED|^(---|FAIL|ok)|--- FAIL"
