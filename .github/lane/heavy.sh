set +e +o pipefail
go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1; export CLOUDEMU_BIN=/tmp/cloudemu
CLOUDEMU_HEAVY=1 go test -count=1 -timeout=60m -v -run 'TestServeScale/|TestCheckpointDoesNotCopyBodies|TestSnapshotStreamsBothWays|TestSnapshotSaveRejectsBundleWithoutEnd|TestSnapshotListReadsHeaderOnly|TestCLISnapshot' ./cmd/cloudemu > /tmp/h.log 2>&1 || rc=1
grep -E '^ *(---|ok|FAIL|panic)|_test.go' /tmp/h.log | cut -c1-300 | tail -80
go test -race -count=1 -timeout=60m ./persist ./features/timetravel ./features/vcr ./server/admin ./internal/memstore ./internal/snapshot ./internal/atomicfile ./server/serverkit || rc=1
exit ${rc:-0}
