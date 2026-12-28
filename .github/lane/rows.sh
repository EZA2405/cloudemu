go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "TestServeEnforceAuth/|TestServeStateRoundTrip//openshift/|TestGuardEveryListenerEnforcesAuth|TestGuardInjectReachesEveryListener" ./cmd/cloudemu
