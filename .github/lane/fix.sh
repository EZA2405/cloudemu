set +e; set +o pipefail
export TMPDIR=$PWD/../tmpx; mkdir -p $TMPDIR; df -h . /tmp | cut -c1-90
go test ./server/wire/azurearm -run TestFailedPreconditionSitesGolden -update >/tmp/u.log 2>&1; echo "sites rc $?"
echo "@@SITES"; git diff -U0 server/wire/azurearm/testdata | grep '^[-+]'; echo "@@SITESEND"
go test -count=1 ./server/wire/... ./server/azure ./server/azure/deployments ./server/azure/vnet ./server/azure/virtualmachines ./providers/azure ./providers/azure/vnet ./providers/azure/virtualmachines ./features/chaos ./features/timetravel >/tmp/t.log 2>&1; echo "tests rc $?"; grep -aE '^ *--- FAIL|^FAIL|_test.go:[0-9]+:|panic:|no space' /tmp/t.log | cut -c1-400 | head -40
go test -count=1 ./cmd/cloudemu -run 'TestServeInject' >/tmp/c.log 2>&1; echo "inject rc $?"; grep -aE '^ *--- FAIL|^FAIL|_test.go:[0-9]+:' /tmp/c.log | cut -c1-400 | head
go clean -testcache
go test -count=1 ./internal/archguard >/tmp/a.log 2>&1; echo "archguard rc $?"; grep -av WARN /tmp/a.log | cut -c1-400 | head -40
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./internal/archguard >/tmp/b.log 2>&1; echo "archguard vs development rc $?"; grep -av WARN /tmp/b.log | cut -c1-500 | head -60
true
