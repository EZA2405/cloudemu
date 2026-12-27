set -x
go test -race -count=1 ./features/recorder ./features/metrics ./features/ratelimit ./features/inject ./server/admin ./persist
go test -race -count=1 -run 'TestFailedSaveIsLoud|TestRebuildStopsBackgroundWork|TestEnginesKeptOnResetAndRestore|TestInjectRace|TestBackendRebuildWhileInUse|TestK8s' ./server/serverkit
go test -race -count=1 ./providers/oci/objectstorage ./server/oci/objectstorage ./providers/azure/databricks ./server/azure/databricks ./providers/aws/batch ./providers/aws/rds ./providers/aws/secretsmanager ./server/aws/cloudwatch
