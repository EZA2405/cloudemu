git worktree add -q -f /tmp/old fc5b27b7f
go build -o /tmp/new.bin ./cmd/cloudemu
(cd /tmp/old && go build -o /tmp/old.bin ./cmd/cloudemu)
go build -race -o /tmp/newrace.bin ./cmd/cloudemu
go test -c -o /tmp/t ./cmd/cloudemu
cd cmd/cloudemu
set +e
rc=0
for s in nosync sync; do for b in old new; do [ $s = sync ] && sync
CLOUDEMU_BIN=/tmp/$b.bin /tmp/t -test.v -test.count=8 -test.run '^(TestPersistRestartPolicy|TestPersistConsistency)$/^(P08a|P09)$' > /tmp/$b.log 2>&1
[ $s$b = syncnew ] && rc=$?
echo "$s $b: $(grep -c -- '    --- PASS' /tmp/$b.log) ok, $(grep -c -- '    --- FAIL' /tmp/$b.log) failed"; done; done
CLOUDEMU_BIN=/tmp/newrace.bin /tmp/t -test.count=1 -test.run 'TestPersistRestorePolicy/P06' 2>&1 | head -30
exit $rc
