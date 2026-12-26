go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeManagementEvents|TestCLI/(CL1|CL4)|TestServeStateRoundTrip//aws/cloudtrail/failed-event|TestServeStateRoundTrip//azure/activitylog/failed-event|TestServeDelivery|TestCLIRestart'
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
