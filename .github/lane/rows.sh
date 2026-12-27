go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeMetrics|TestServeManagementEvents'
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
go test -count=1 ./server ./server/aws/... ./server/gcp ./providers/azure/eventgrid ./providers/azure
go test -count=1 ./server/azure/...
