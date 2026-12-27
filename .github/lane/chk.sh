set +e
rc=0
go vet ./... 2>&1 | grep -v '^#' | head -60; [ ${PIPESTATUS[0]} = 0 ] || rc=1
go test -count=1 ./internal/archguard/... 2>&1 | grep -v '^ok\|^PASS\|^=== ' | cut -c1-500 | head -250
go test -count=1 ./persist ./providers ./cmd/cloudemu -run TestGuard 2>&1 | cut -c1-500 | tail -60
go generate ./... 2>&1 | tail; go run ./internal/compatgen 2>&1 | tail -30; echo compat $?; git status --short
exit $rc
