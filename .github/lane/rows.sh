go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestServeStateRoundTrip//gcp|TestServeWorkers/serve/cloudlogging-under-lock' ./cmd/cloudemu
cd contrib/terraform && go test -count=1 -run 'TestTerraformLifecycle/gcp-core' .
