go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m -v . -run "TestTerraformLifecycle/^azure-core(-enforce-auth)?$"
