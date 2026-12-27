go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -timeout 30m -run 'TestTerraformLifecycle/databricks-core' .
