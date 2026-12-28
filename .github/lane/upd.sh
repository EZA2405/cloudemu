go run ./internal/coveragegen
go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu
go test -count=1 -run TestGoldenStateRestores ./cmd/cloudemu -update 2>&1 | tail -15 | cut -c1-400 || true
go test -count=1 -run TestGuardFormatBump ./persist -update 2>&1 | tail -15 | cut -c1-400 || true
go test -count=1 -run TestGuardSnapshotKeys ./persist -update 2>&1 | tail -15 | cut -c1-400 || true
go run ./internal/compatgen > /tmp/compat.log 2>&1; echo "compatgen rc=$?"; tail -5 /tmp/compat.log | cut -c1-300
git status --short | head -40
echo PATCHSTART; git diff --binary | gzip -9 | base64 -w 200; echo PATCHEND
go test -count=1 ./persist ./internal/servetest/... ./internal/archguard/... 2>&1 | grep -v 'no test files' | cut -c1-500
