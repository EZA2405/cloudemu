go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 20m -run 'TestServeEnforceAuth|TestServeRouter' ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 20m -run 'TestServeStateRoundTrip//(k8s|openshift)/' ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestServeStateRoundTrip//aws/eks' ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestCLI/CL2|TestCLI/CL3' ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_TF_LEG=k8s go test -count=1 -timeout 25m -run TestTerraformLifecycle .
