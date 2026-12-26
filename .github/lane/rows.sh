go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m ./cmd/cloudemu -run 'TestServeRouter/aws/|TestCLI/CL1|TestServeEnforceAuth|TestServeAuth|EnforceAuth'
cd contrib/terraform && CLOUDEMU_TF_LEG=aws go test -count=1 -timeout 40m -run TestTerraformLifecycle .
