go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_HEAVY=1 go test -v -count=1 -timeout 30m ./cmd/cloudemu -run "TestPersistConsistency/P10|TestGoldenStateRestores|TestStateRoundTrip|TestEKSClusterAndDataPlaneOneInstant"
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m ./cmd/cloudemu -run "TestServeStateRoundTrip"
