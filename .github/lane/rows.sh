go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 50m ./cmd/cloudemu -run '^(TestServeStateRoundTrip|TestGuardStateRowsCoverSnapshotKeys|TestStateRowsCoverSnapshotKeysCatches)$'
