go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "TestServeScope" ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run "TestServeStateRoundTrip/.*/azure/databricks" ./cmd/cloudemu
docker build -q -t cloudemu:local .
CLOUDEMU_IMAGE=cloudemu:local CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "TestServeScope/azure/databricks" ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -timeout 30m -run "TestTerraformLifecycle/(databricks-core)" .
