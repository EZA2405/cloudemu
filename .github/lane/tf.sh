go build -o /tmp/ce ./cmd/cloudemu && cd contrib/terraform && CLOUDEMU_BIN=/tmp/ce go test -count=1 -timeout 25m -v . -run 'TestTerraformLifecycle/^azure-core(-enforce-auth)?$'
