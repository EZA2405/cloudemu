go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 ./server/serverkit/... -run 'TestServeWireErrors/aws/'
