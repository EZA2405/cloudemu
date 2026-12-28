go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m ./cmd/cloudemu -run "TestServeStateRoundTrip/crash"
go generate ./...
git diff --exit-code
