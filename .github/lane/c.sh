go test -count=1 ./server/azure/...
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 ./cmd/cloudemu -run 'TestServeEnforceAuth/|TestServeRouter/|TestServeManagementEvents/'
CLOUDEMU_SERVE=guards go test -count=1 ./cmd/cloudemu .
