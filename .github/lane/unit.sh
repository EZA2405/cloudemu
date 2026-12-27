go test -count=1 ./server ./server/aws/... ./server/gcp ./server/openshift/... ./providers/aws ./providers/aws/s3 ./providers/aws/cloudtrail ./providers/azure ./providers/azure/monitor ./providers/azure/eventgrid ./services/storage/... ./internal/servetest/...
go test -count=1 ./server/azure ./server/azure/eventgrid ./server/azure/monitor
go test -race -count=1 ./providers/aws/s3 ./providers/aws/cloudtrail ./providers/azure/monitor ./server ./server/azure/eventgrid
go test -count=1 -run TestAWSMetricsEmission .
go test -count=1 -run 'TestGoldenState|TestGuard' ./cmd/cloudemu
go test -count=1 -run TestGuard ./internal/archguard/... ./persist ./providers
