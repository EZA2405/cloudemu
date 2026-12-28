go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m ./cmd/cloudemu -run "TestServeStateRoundTrip/graceful"
go vet ./...
go run ./internal/compatgen
git diff --exit-code docs/compat
