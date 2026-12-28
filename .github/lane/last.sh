set +e; set +o pipefail
go build ./... 2>&1 | tail -5; echo "build rc ${PIPESTATUS[0]}"
go test -race -count=1 ./providers/azure/armdeployments ./server/azure/deployments ./providers/azure 2>&1 | grep -a '^ok\|FAIL\|_test.go:[0-9]*:' | cut -c1-300
go test -count=1 ./internal/archguard ./server/azure ./server/wire/... 2>&1 | grep -a '^ok\|FAIL\|_test.go:[0-9]*:' | cut -c1-300
go test -count=1 -timeout 20m -run 'TestGoldenStateRestores' ./cmd/cloudemu 2>&1 | grep -a '^ok\|FAIL\|_test.go:[0-9]*:' | cut -c1-300
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71 ./providers/azure/... ./server/azure/... ./server/wire/... ./services/... 2>&1 | tail -4
go generate ./... >/dev/null 2>&1; echo "dirty after generate:"; git diff --stat | tail -3
true
