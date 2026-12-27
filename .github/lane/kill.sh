go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -timeout 20m -run 'TestGateStopWithOpenRequest|TestGateBackgroundWorkIsSaved' ./cmd/cloudemu 2>&1 | cut -c1-700
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -timeout 20m -run 'TestGateKill' ./cmd/cloudemu 2>&1 | cut -c1-700 | tail -150
