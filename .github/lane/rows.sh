go build -o /tmp/cloudemu ./cmd/cloudemu
git worktree add -f /tmp/old 1dec7a671
(cd /tmp/old && go build -o /tmp/cloudemu-old ./cmd/cloudemu)
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m ./cmd/cloudemu -run 'TestStopWithOpenRequests|TestServeLiveTail|TestLongRequestsDoNotBlockSnapshot|TestServeWorkers|TestPersistRestartPolicy|TestStateFileChanged|TestGuardEveryPersist|TestServePersist'
echo "--- the old binary must fail"
CLOUDEMU_BIN=/tmp/cloudemu-old go test -count=1 -timeout 25m ./cmd/cloudemu -run 'TestStopWithOpenRequests' > /tmp/old.log 2>&1 && exit 1
grep -E '^ *--- ' /tmp/old.log
