set +e +o pipefail
go test -race -count=1 -timeout=40m ./features/intercept ./features/chaos ./features/recorder ./features/metrics ./features/ratelimit ./features/inject ./server/admin ./internal/containers ./providers/gcp/bigquery ./providers/gcp/resourcemanager ./providers/gcp/vpc ./providers/gcp/compute ./providers/azure/virtualmachines ./providers/azure/eventgrid ./providers/azure/blobstorage ./providers/oci/objectstorage ./providers/aws/batch ./providers/aws/rds ./server/gcp ./server/gcp/vpc ./server/gcp/compute ./server/gcp/resourcemanager ./server/azure/eventgrid ./server/azure/virtualmachines ./server/oci/objectstorage || rc=1
go test -race -count=1 -run 'TestInjectRace|TestBackendRebuildWhileInUse' ./server/serverkit || rc=1
go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m -v -run 'TestTerraformLifecycle/^(gcp-project|gcp-compute-network|gcp-core|azure-vm-network|azure-core|azure-eventgrid)$/serve/' . > /tmp/tf.log 2>&1 || rc=1
grep -E '^ *--- |^ok|^FAIL|Error' /tmp/tf.log | cut -c1-250 | head -90
exit ${rc:-0}
