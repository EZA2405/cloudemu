go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeScope/aws/|TestPersistRestorePolicy/aws-'
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeStateRoundTrip//aws/'
go test -count=1 ./cmd/... ./persist/... ./providers/aws/... ./providers/azure/vnet/... ./services/scope/... ./features/... ./seed/...
