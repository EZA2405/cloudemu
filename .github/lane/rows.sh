go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeScope/aws/|TestPersistRestorePolicy/aws-'
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeStateRoundTrip//aws/'
go test -count=1 ./server/serverkit/... ./server/serveflags/... ./server/wire/... ./server/admin/... ./services/scope/... ./providers/azure/vnet/... ./features/... ./seed/...
