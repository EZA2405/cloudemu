docker build -t cloudemu:local .
docker build -t cloudemu:engines -f contrib/server/Dockerfile .
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_IMAGE=cloudemu:local CLOUDEMU_ENGINES_IMAGE=cloudemu:engines CLOUDEMU_LEG=other go test -count=1 -timeout 15m ./cmd/cloudemu -run "TestDockerDocumentedCommands"
