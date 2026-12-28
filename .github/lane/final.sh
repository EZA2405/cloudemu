set -e
golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./internal/servetest/...
go test -count=30 -run 'KeyPaths|Shift|Contains' ./internal/servetest
go test -race -count=1 -run 'KeyPaths|Shift|Contains' ./internal/servetest
go test -count=1 ./internal/archguard/... ./internal/servetest
go test -count=1 -run TestGuardFormatBump ./persist -update
git diff --exit-code -- persist/testdata || { echo "GOLDEN CHANGED"; exit 1; }
go test -count=1 -run TestGuard ./persist
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=3 -run 'TestGoldenStateRestores$' ./cmd/cloudemu
