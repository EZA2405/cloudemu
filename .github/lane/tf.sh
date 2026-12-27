cd contrib/terraform && CLOUDEMU_TF_LEG=azure go test -count=1 -timeout 40m -run TestTerraformLifecycle .
cd contrib/server && go vet . && go test -count=1 -run "Azure|Config|Serve" .
cd contrib/dockerengine && go vet ./container ./azurefunctions
