go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && go vet .
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_TF_LEG=azure go test -count=1 -timeout=25m -run 'TestTerraformLifecycle/azure-vm-network' -v .
