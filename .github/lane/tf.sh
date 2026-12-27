go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go -C contrib/terraform test -count=1 -v -timeout 20m -run "TestTerraformLifecycle/^(azure-eventgrid|azure-containers-events)$/serve/" .
