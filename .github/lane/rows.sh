go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestServeStateRoundTrip//aws' ./cmd/cloudemu
cd contrib/terraform && go test -count=1 -run 'TestTerraformLifecycle/basic' .
