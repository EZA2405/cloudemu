go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_SCALE=1 CLOUDEMU_BIN=/tmp/cloudemu go test -v -count=1 -timeout=30m -run "TestServeScale/J09" ./cmd/cloudemu
