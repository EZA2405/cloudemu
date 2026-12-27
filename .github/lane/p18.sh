go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=25 -timeout 60m -v -run '^TestRGDeleteNeverSnapshotsDeleting$' ./cmd/cloudemu
