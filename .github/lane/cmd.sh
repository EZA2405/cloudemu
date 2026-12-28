set +e; set +o pipefail
go test -count=1 ./cmd/... >/tmp/c.log 2>&1; echo "cmd rc $?"; grep -a '^ok\|FAIL\|panic:\|_test.go:[0-9]*:' /tmp/c.log | grep -av 'WARN' | cut -c1-500 | tail -60
true
