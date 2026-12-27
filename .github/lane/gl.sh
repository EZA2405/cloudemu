set +e
rc=0
golangci-lint run --timeout=20m --new-from-rev=origin/arch/pr2 ./... 2>&1 | tail -30 | cut -c1-240; [ ${PIPESTATUS[0]} = 0 ] || rc=1
go build ./... || rc=1
go vet ./... 2>&1 | grep -v '^#' | head -40; [ ${PIPESTATUS[0]} = 0 ] || rc=1
for m in terraform testcontainers realengine dockerengine server; do (cd contrib/$m && go build ./... && go vet ./...) && echo "contrib $m ok" || { echo "contrib $m FAIL"; rc=1; }; done
go build -o /tmp/cloudemu ./cmd/cloudemu; export CLOUDEMU_BIN=/tmp/cloudemu
go test -count=1 -timeout 30m ./cmd/cloudemu > /tmp/o 2>&1 || rc=1
grep -E '^(ok|FAIL|--- FAIL|panic)|^ +--- FAIL|_test.go:[0-9]+:' /tmp/o | cut -c1-400 | head -60
exit $rc
