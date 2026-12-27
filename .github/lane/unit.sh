go test -count=1 ./server ./server/aws ./server/aws/s3 ./server/aws/s3control ./server/gcp ./server/azure ./server/azure/eventgrid ./server/azure/monitor ./providers/aws ./providers/aws/s3 ./providers/aws/cloudtrail ./providers/azure ./providers/azure/monitor ./providers/azure/eventgrid ./services/storage/... ./services/cloudtrail/... ./services/monitoring/... ./internal/servetest
go test -race -count=1 ./providers/aws/s3 ./providers/aws/cloudtrail ./providers/azure/monitor ./server/azure/eventgrid
go test -count=1 -run TestAWSMetricsEmission .
go test -count=1 -run 'TestGoldenState|TestGuard' ./cmd/cloudemu
go test -count=1 -run TestGuard ./internal/archguard/... ./persist ./providers ./internal/servetest/runcheck
