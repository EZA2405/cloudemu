go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 50m ./cmd/cloudemu -run '^(TestServeStateRoundTrip|TestGuardStateRowsCoverSnapshotKeys|TestStateRowsCoverSnapshotKeysCatches|TestGuardEveryListenerEnforcesAuth|TestGuardInjectReachesEveryListener|TestServeEnforceAuth)$'
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run '^TestCLIRestart$/^az-(eventhubs-namespace|synapse-workspace|servicebus-namespace)$'
for t in linux/arm64 darwin/arm64 windows/amd64; do CGO_ENABLED=0 GOOS="${t%/*}" GOARCH="${t#*/}" go build -o /dev/null ./cmd/cloudemu || exit 1; done
