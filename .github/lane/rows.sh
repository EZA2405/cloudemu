go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "TestServeEnforceAuth/gcp/auth|TestServeManagementEvents/gcp/audit|TestGuardEveryListenerEnforcesAuth" ./cmd/cloudemu
go vet ./cmd/cloudemu
