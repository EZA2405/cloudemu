cd contrib/terraform && CLOUDEMU_TF_LEG=azure go test -count=1 -v -timeout 60m -run "^TestTerraformLifecycle$" . | grep -E "^(---|FAIL|ok)|--- FAIL|Services"
