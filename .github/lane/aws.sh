cd contrib/terraform && CLOUDEMU_TF_LEG=aws-serve go test -count=1 -v -timeout 60m -run "^TestTerraformLifecycle$" . | grep -E "^(---|FAIL|ok)|--- FAIL|Services"
cd contrib/terraform && CLOUDEMU_TF_LEG=k8s go test -count=1 -v -timeout 60m -run "^TestTerraformLifecycle$" . | grep -E "^(---|FAIL|ok)|--- FAIL|Services"
cd contrib/terraform && CLOUDEMU_TF_LEG=oci go test -count=1 -v -timeout 60m -run "^TestTerraformLifecycle$" . | grep -E "^(---|FAIL|ok)|--- FAIL|Services"
