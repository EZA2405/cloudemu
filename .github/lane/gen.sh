set +e
git add -A .
go run ./internal/clonegen; go run ./internal/interceptgen
go build ./... || exit 1
go generate ./... 2>&1 | tail -20
(cd contrib/server && go mod tidy); go mod tidy
go test -count=1 -run TestGuardDriverMethodsOnlyGrow ./internal/archguard -update 2>&1 | tail -3
export CLOUDEMU_BIN=/tmp/cloudemu
go build -o /tmp/cloudemu ./cmd/cloudemu
cp persist/testdata/format_keys.golden /tmp/fk-old
for i in 1 2 3 4; do
go test -count=1 -timeout 20m -run '^TestGoldenStateRestores$' ./cmd/cloudemu -update 2>&1 | tail -5
go test -count=1 -run '^TestGuardFormatBump$|^TestGuardSnapshotKeys$' ./persist -update 2>&1 | tail -5
LC_ALL=C sort /tmp/fk-old > /tmp/a; LC_ALL=C sort persist/testdata/format_keys.golden > /tmp/b
echo "TRY $i lost $(comm -23 /tmp/a /tmp/b | wc -l) added $(comm -13 /tmp/a /tmp/b | wc -l)"
comm -23 /tmp/a /tmp/b | sed "s/^/LOST$i /" | head -150; comm -13 /tmp/a /tmp/b | sed "s/^/ADDED$i /" | cut -c1-200 | head -100
done
git diff --stat | tail -40
git diff --binary > /tmp/p; gzip -9 < /tmp/p | base64 -w 3000 | sed 's/^/PATCH1 /'; echo
go run ./internal/compatgen; echo "compatgen exit $?"; git status --short docs/compat
for m in contrib/*/; do [ -f $m/go.mod ] || continue; (cd $m && echo "== $m" && go build ./... && go vet ./...) 2>&1 | tail -20; done
exit 0
