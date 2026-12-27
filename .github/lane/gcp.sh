cd contrib/terraform && CLOUDEMU_TF_LEG=gcp go test -count=1 -v -timeout 60m -run "^TestTerraformLifecycle$" . | grep -E "^(---|FAIL|ok)|--- FAIL|Services"
