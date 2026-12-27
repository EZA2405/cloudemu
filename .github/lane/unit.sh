go run ./internal/interceptgen -dir providers/azure/cosmosdb -service database
git diff --exit-code -- providers | head -40
go test -count=1 ./providers/azure/cosmosdb/... ./server/azure/cosmosaccount ./providers/aws/s3 ./server/aws/s3 ./providers/azure/databricks ./server/azure/databricks/... ./server/azure
git config --global --add safe.directory "$PWD" || true
git show 03d5dcd95:providers/aws/s3/notification.go > providers/aws/s3/notification.go
git show 03d5dcd95:providers/azure/databricks/dataplane.go > providers/azure/databricks/dataplane.go
(go test -count=1 -run 'TestBucketNotificationIsolation|TestConcurrentJob|TestConcurrentPerm' ./providers/aws/s3 ./providers/azure/databricks  2>&1) | head -60 | tee /tmp/red.txt || true
grep -q -- '--- FAIL: TestBucketNotificationIsolation' /tmp/red.txt
grep -q -- '--- FAIL: TestConcurrentJobUpdates' /tmp/red.txt
grep -q -- '--- FAIL: TestConcurrentPermissionUpdates' /tmp/red.txt
