git worktree add -q --detach /tmp/base ee7d7eb25 && (cd /tmp/base && go build -o /tmp/cloudemu-base ./cmd/cloudemu)
CLOUDEMU_BIN=/tmp/cloudemu-base go test -count=1 -v -timeout 5m -run 'TestGateStopWithOpenRequest|TestGateBackgroundWorkIsSaved' ./cmd/cloudemu 2>&1 | cut -c1-500 | sed 's/^/BASE /' | grep -E 'GATE|---|zz_|ok|FAIL|rror'
go build -race -o /tmp/cloudemu ./cmd/cloudemu || exit 1
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -timeout 25m -run 'TestGateKill' ./cmd/cloudemu 2>&1 | cut -c1-700 | tail -100
