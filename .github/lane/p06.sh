git worktree add -f /tmp/old fc5b27b7f
go build -race -o /tmp/new.bin ./cmd/cloudemu
(cd /tmp/old && go build -race -o /tmp/old.bin ./cmd/cloudemu)
go test -c -o /tmp/t ./cmd/cloudemu
cd cmd/cloudemu
set +e
for b in old new; do CLOUDEMU_BIN=/tmp/$b.bin /tmp/t -test.count=40 -test.run 'TestPersistRestorePolicy/P06' > /tmp/$b.log 2>&1; echo "$b: $(grep -c -- '    --- PASS\|^ok\|^PASS' /tmp/$b.log) ok, $(grep -c -- '    --- FAIL' /tmp/$b.log) failed of 40"; done
exit 0
