go test -count=1 ./server/... ./providers/aws/cloudtrail ./providers/azure/... ./internal/servetest/... ./services/cloudtrail/... ./services/monitoring/...
go test -count=1 -run "TestGoldenState|TestGuard" ./cmd/cloudemu
go test -race -count=1 ./providers/azure/monitor ./providers/aws/cloudtrail ./server
go test -race -count=1 ./server/azure ./server/azure/eventgrid
