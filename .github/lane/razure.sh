set -o pipefail
export CLOUDEMU_LEG=azure
go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
export CLOUDEMU_BIN=/tmp/cloudemu
go test -count=1 -timeout 40m ./cmd/cloudemu ./internal/servetest/... 2>&1 | grep -E "^ *--- FAIL|^ok|^FAIL|_test.go:|roundtrip.go" | cut -c1-400 | head -120
