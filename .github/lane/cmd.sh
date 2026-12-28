set +e; set +o pipefail
go vet ./providers/azure/armdeployments ./server/azure/deployments 2>&1 | tail
go test -race -count=1 ./providers/azure/armdeployments ./server/azure/deployments 2>&1 | grep -a '^ok\|FAIL\|_test.go:[0-9]*:' | cut -c1-300
go test -count=1 ./server/azure ./persist/... ./server/wire/azurearm 2>&1 | grep -a '^ok\|FAIL\|_test.go:[0-9]*:' | cut -c1-300
go test -count=1 -timeout 40m ./cmd/... >/tmp/c.log 2>&1; echo "cmd rc $?"; grep -a '^ok\|FAIL\|panic:\|_test.go:[0-9]*:' /tmp/c.log | grep -av 'WARN' | cut -c1-500 | tail -60
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71 ./providers/azure/armdeployments/... 2>&1 | tail -4
true
