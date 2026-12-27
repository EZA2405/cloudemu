set +e
git add -A .
P="$(cat /dev/null)"
go run ./internal/clonegen; go run ./internal/interceptgen
go build ./... || exit 1
go vet ./internal/... ./server/... ./providers/aws/... ./providers/azure/... ./providers/gcp/... ./services/... ./cmd/... 2>&1 | grep -v '^#' | head -60
go generate ./... 2>&1 | tail -20
go test -count=1 -run 'TestMarkersGolden|TestInterceptgenGolden' ./internal/interceptgen -update 2>&1 | tail -3
go test -count=1 -run 'TestGuardDriverMethodsOnlyGrow|TestGuardHandlersWriteNoRules' ./internal/archguard -update 2>&1 | tail -3
export CLOUDEMU_BIN=/tmp/cloudemu
go build -o /tmp/cloudemu ./cmd/cloudemu
cp persist/testdata/format_keys.golden /tmp/fk-old; LC_ALL=C sort /tmp/fk-old > /tmp/a
for i in 1 2 3 4 5 6 7 8; do
go test -count=1 -timeout 20m -run '^TestGoldenStateRestores$' ./cmd/cloudemu -update 2>&1 | tail -5
go test -count=1 -run '^TestGuardFormatBump$|^TestGuardSnapshotKeys$' ./persist -update 2>&1 | tail -5
LC_ALL=C sort persist/testdata/format_keys.golden > /tmp/b
comm -23 /tmp/a /tmp/b | grep -v '/handlerstate/\*\|/gcp/services/[a-z]*/op\(erations\|Seq\)' > /tmp/lost
echo "TRY $i unexplained lost $(wc -l < /tmp/lost)"; [ -s /tmp/lost ] || break
done
sed "s/^/LOST /" /tmp/lost | head -60
comm -13 /tmp/a /tmp/b | sed "s/^/ADDED /" | cut -c1-200
git diff --stat | tail -60
git diff --binary > /tmp/p; gzip -9 < /tmp/p | base64 -w 3000 | sed 's/^/PATCH1 /'; echo
go run ./internal/compatgen; echo "compatgen exit $?"; git status --short docs/compat
CLOUDEMU_RATCHET_BASE=origin/arch/pr2 go test -count=1 ./internal/archguard/... 2>&1 | grep -v '^ok\|^PASS\|^=== ' | grep -v 'the test services/' | sed 's/^/GUARD /' | cut -c1-400 | head -300
go test -count=1 ./persist ./providers ./cmd/cloudemu -run TestGuard 2>&1 | cut -c1-300 | tail -30
go test -count=1 ./internal/servetest/... ./internal/interceptgen ./internal/clonegen ./internal/coveragegen 2>&1 | cut -c1-300 | tail -30
exit 0
