set -e
go test -count=30 -run 'KeyPaths' ./internal/servetest
# the new test on the old normalizer
git show origin/arch/pr3:internal/servetest/golden.go > internal/servetest/golden.go
if go test -count=1 -run 'KeyPaths' ./internal/servetest > /tmp/k.log 2>&1; then echo "OLD CODE DID NOT FAIL"; exit 1; fi
head -5 /tmp/k.log | cut -c1-250
git checkout HEAD -- internal/servetest/golden.go
echo "OLD CODE FAILS AS EXPECTED"
go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu
# three new exports of the rows: the key file stays the same
for i in 1 2 3; do
  sed -i 's/"Name"/"NameOld"/' cmd/cloudemu/testdata/state_golden.json
  go test -count=1 -run 'TestGoldenStateRestores$' ./cmd/cloudemu -update
  go test -count=1 -run 'TestGuardFormatBump$' ./persist -update
  sha256sum persist/testdata/format_keys.golden
  git diff --stat -- persist/testdata/format_keys.golden
done
