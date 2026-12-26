go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeManagementEvents|TestCLI/CL1/cloudtrail-lookup-failed|TestServeStateRoundTrip//aws/cloudtrail/failed-event|TestServeStateRoundTrip//azure/activitylog/failed-event'
go test -count=1 -v -run TestTagsAPIRecordsOneOperation ./server/azure
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
