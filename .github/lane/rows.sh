go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeMetrics|TestServeScale/^(J01|J03)$|TestServeStateRoundTrip//aws/(s3|cloudtrail)|TestServeStateRoundTrip//azure/(activitylog|monitor)|TestServeManagementEvents|TestCLI/(CL1|CL4)|TestServeWorkers'
docker build -t cloudemu:local .
CLOUDEMU_IMAGE=cloudemu:local go test -count=1 -run 'TestServeMetrics|TestServeManagementEvents' ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run 'TestTerraformLifecycle/s3-bucket-metric' .
