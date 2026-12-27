set +e
rc=0
go vet ./... 2>&1 | grep -v '^#' | head -60; [ ${PIPESTATUS[0]} = 0 ] || rc=1
CLOUDEMU_RATCHET_BASE=origin/arch/pr2 go test -count=1 ./internal/archguard/... 2>&1 | grep -v '^ok\|^PASS\|^=== ' | cut -c1-500 | head -250
go test -count=1 ./persist ./providers ./cmd/cloudemu -run TestGuard 2>&1 | cut -c1-500 | tail -60
go test -count=1 ./internal/servetest/... ./internal/interceptgen ./internal/clonegen ./internal/coveragegen 2>&1 | cut -c1-500 | tail -40
exit $rc
