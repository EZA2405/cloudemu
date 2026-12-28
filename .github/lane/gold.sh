go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 20m -run TestGoldenStateRestores ./cmd/cloudemu -update
go test -count=1 -run TestGuardFormatBump ./persist -update
go test -count=1 -run TestGuardSnapshotKeys ./persist -update
git diff --stat
echo PATCHBEGIN; git diff --binary | gzip -9 | base64 -w 200; echo PATCHEND
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 20m -run TestGoldenState ./cmd/cloudemu
go test -count=1 -timeout 20m ./persist
