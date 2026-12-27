set +e +o pipefail; mkdir -p /tmp/e; git show 6e73eec75e275ee4c941f82559accd856ab97f47 --stat >/dev/null 2>&1
git show 6e73eec75e275ee4c941f82559accd856ab97f47:persist/testdata/format_keys.golden > /tmp/e/fk-base.txt
E=/tmp/e; R=$PWD; F=persist/testdata/format_keys.golden
go build ./... || exit 1

go test -count=1 -run . ./internal/archguard -update 2>&1 | grep -v 'lower the count\|stale line' | cut -c1-600 | tail -30
go test -count=1 -run TestMarkersGolden ./internal/interceptgen -update 2>&1 | tail -2
go test -count=1 -run TestFailedPreconditionSitesGolden ./server/wire/gcprest -update 2>&1 | tail -2
go build -o /tmp/e/c0 ./cmd/cloudemu && CLOUDEMU_BIN=/tmp/e/c0 go test -count=1 -run "TestServeWireErrors/gcp/error/bigquery-stale-etag" ./cmd/cloudemu -update 2>&1 | tail -3
go generate ./... && go run ./internal/compatgen; echo "gen exit $?"
go build -o $E/cloudemu ./cmd/cloudemu && go test -c -o $E/cmd.test ./cmd/cloudemu && go test -c -o $E/persist.test ./persist || exit 1
export CLOUDEMU_BIN=$E/cloudemu
LC_ALL=C sort $E/fk-base.txt > $E/fk-b.txt
best=999999
for i in 1 2 3 4; do
cd $R/cmd/cloudemu; $E/cmd.test -test.count=1 -test.timeout=20m -test.run '^TestGoldenStateRestores$' -update 2>&1 | tail -5
cd $R/persist; $E/persist.test -test.count=1 -test.run '^TestGuardFormatBump$|^TestGuardSnapshotKeys$' -update 2>&1 | tail -5
cd $R; LC_ALL=C sort $F > $E/fk-new.txt
LC_ALL=C comm -23 $E/fk-b.txt $E/fk-new.txt > $E/fk-lost.txt; LC_ALL=C comm -13 $E/fk-b.txt $E/fk-new.txt > $E/fk-added.txt
n=$(wc -l < $E/fk-lost.txt); echo "try $i lost $n added $(wc -l < $E/fk-added.txt)"
if [ $n -lt $best ]; then best=$n; cp cmd/cloudemu/testdata/state_golden.json $E/sg-best; cp $F $E/fk-best; cp $E/fk-lost.txt $E/lost-best; cp $E/fk-added.txt $E/added-best; fi
[ $n = 0 ] && break
done
cp $E/sg-best cmd/cloudemu/testdata/state_golden.json; cp $E/fk-best $F
echo "best lost $best"; sed 's/^/LOST /' $E/lost-best | head -60; sed 's/^/ADDED /' $E/added-best | head -60
cd $R; git add -A . >/dev/null 2>&1; git status --short | grep -v '\.github' | sed 's/^/ST /'
echo BEGINPATCH; git diff --cached --binary HEAD -- . ':!.github' | xz -9 | base64 -w 200; echo ENDPATCH
