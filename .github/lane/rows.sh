go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 ./cmd/cloudemu -run 'TestServeWireErrors/'
go run ./internal/compatgen
git diff --stat --exit-code docs/compat
