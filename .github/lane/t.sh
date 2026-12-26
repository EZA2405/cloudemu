go test -count=1 ./server/gcp/pubsub ./server/gcp/gcs . -run "UnknownProject"
go test -count=1 -v ./cmd/cloudemu -run "TestServeContainers/gcp" 2>&1 | grep -E "^ *--- |_test.go|^FAIL|^ok"
(cd contrib/terraform && TF_LEG=gcp go test -count=1 -v -run "TestTerraformLifecycle/gcp-project" . 2>&1 | grep -E "^ *--- |_test.go|^FAIL|^ok")
