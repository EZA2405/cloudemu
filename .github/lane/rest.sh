set +e; set +o pipefail
go test -count=1 ./cmd/... >/tmp/c.log 2>&1; echo "cmd rc $?"; grep '^ok\|FAIL\|panic' /tmp/c.log | cut -c1-300 | tail -20
go test -count=1 . >/tmp/r.log 2>&1; echo "root rc $?"; grep '^ok\|FAIL\|panic' /tmp/r.log | cut -c1-300 | tail -20
go test -count=1 ./server/azure/... >/tmp/s.log 2>&1; echo "server azure rc $?"; grep '^--- FAIL\|^FAIL\|panic' /tmp/s.log | cut -c1-300 | tail -20
D=$(git diff --name-only 4aa9dcf71 -- '*.go' | xargs -n1 dirname | sort -u | sed 's#^#./#' | grep 'providers/azure/v\|server/azure/v')
go test -race -count=1 $D >/tmp/ra.log 2>&1; echo "race rc $?"; grep '^ok\|^FAIL\|DATA RACE' /tmp/ra.log | cut -c1-200
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71 ./providers/azure/... ./server/azure/... ./services/... 2>&1 | tail -5
true
