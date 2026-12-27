cd contrib/terraform && CLOUDEMU_TF_LEG=aws-serve go test -count=1 -v -timeout 60m -run "^TestTerraformLifecycle$" . | grep -E "CHANGED|^(---|FAIL|ok)|--- FAIL"
