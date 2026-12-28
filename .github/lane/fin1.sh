set +e; set +o pipefail
F='^--- FAIL|^    --- FAIL|^FAIL|_test.go:[0-9]+:|panic:|DATA RACE'
go generate ./... >/tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
echo "dirty:"; git status --short | head
go build ./... 2>&1 | head -40; go vet ./... 2>&1 | grep -v '^#' | head -20
go test -count=1 ./server/... ./services/... ./seed/... ./persist/... ./features/... ./internal/... . >/tmp/t.log 2>&1; echo "tests rc $?"; grep -aE "$F" /tmp/t.log | cut -c1-400 | head -60
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./internal/archguard 2>&1 | cut -c1-500 | grep -v '^ok' | head -60
echo "=== lint"; golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71 ./... 2>&1 | grep -v 'level=warning' | tail -30
true
