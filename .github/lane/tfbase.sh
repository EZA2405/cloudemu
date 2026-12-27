git worktree add /tmp/b 763868ec9
cd /tmp/b/contrib/terraform && CLOUDEMU_TF_LEG=azure go test -count=1 -timeout 50m -run 'TestTerraformLifecycle/azure-containers-events' .
