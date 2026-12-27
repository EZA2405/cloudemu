git worktree add /tmp/c 149507cf3
cd /tmp/c/contrib/terraform && CLOUDEMU_TF_LEG=azure go test -count=1 -timeout 50m -run 'TestTerraformLifecycle/azure-containers-events' .
