go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m -v -run "TestServeEnforceAuth/|TestServeStateRoundTrip|TestRestoreRejectsInconsistentBundle|TestCLI/CL2|TestGuardInjectReachesEveryListener" ./cmd/cloudemu
