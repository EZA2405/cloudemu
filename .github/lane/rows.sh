go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m ./cmd/cloudemu -run "TestCLI/CL4|TestServeEnforceAuth/azure|TestServeScope/azure"
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m . -run 'TestTerraformLifecycle/^azure-core(-enforce-auth)?$'
