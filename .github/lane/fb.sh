set +e
golangci-lint run --timeout=20m --new-from-rev=HEAD~4 ./... 2>&1 | tail -40 | cut -c1-240
go test -count=1 -timeout 40m ./server/azure/... ./server/wire/...  > /tmp/o 2>&1; rc=$?
grep -E '^(FAIL|--- FAIL|panic)|^ +--- FAIL|_test.go:[0-9]+:' /tmp/o | cut -c1-400 | head -80
echo "ok packages $(grep -c '^ok' /tmp/o), exit $rc"
exit $rc
