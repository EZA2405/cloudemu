set -e
go test -c -o /tmp/new.test ./internal/archguard
( cd internal/archguard && /tmp/new.test -test.run 'TestFakeCommandsStartInParallel|TestCIRunsExactCommandsCatches|TestGuardCIRunsExactCommands' -test.count=30 -test.parallel 16 > /tmp/new.log 2>&1 ) || { tail -40 /tmp/new.log; exit 1; }
tail -2 /tmp/new.log
echo "30 GREEN ON THE NEW CODE"
sed -i '/syscall.ForkLock/d; /^\t"syscall"$/d' internal/archguard/ci_script_test.go
go test -c -o /tmp/old.test ./internal/archguard
cd internal/archguard
if /tmp/old.test -test.run 'TestFakeCommandsStartInParallel' -test.count=10 -test.parallel 16 > /tmp/old.log 2>&1; then echo "OLD CODE DID NOT FAIL"; exit 1; fi
grep -m3 'exited 126' /tmp/old.log
grep -c -- '--- FAIL: TestFakeCommandsStartInParallel (' /tmp/old.log
echo "OLD CODE FAILS AS EXPECTED"
