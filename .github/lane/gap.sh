go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_HEAVY=1 go test -count=1 -v -run TestCheckpointDoesNotCopyBodies ./cmd/cloudemu
