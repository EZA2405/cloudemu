go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=20m -run "TestServeScope" ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=25m -run "TestServeStateRoundTrip/.*/azure" ./cmd/cloudemu
