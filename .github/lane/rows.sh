go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m ./cmd/cloudemu -run "TestServeStateRoundTrip//azure/synapse/|TestGoldenStateRestores"
