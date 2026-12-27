set +e +o pipefail
go test -race -count=1 -timeout=40m ./providers/gcp/bigtable/... ./providers/gcp/clouddns/... ./providers/gcp/dataproc/... ./providers/gcp/gke/... ./providers/gcp/pubsub/... ./providers/gcp/spanner/... ./providers/gcp/vertexai/... ./providers/operations/... ./server/gcp/clouddns ./server/gcp/dataproc ./server/gcp/gke ./server/gcp/pubsub ./server/gcp/spanner ./server/grpc/bigtableadmin || rc=1
go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 30m -v -run 'TestTerraformLifecycle/^(gcp-lro-provider-only|gcp-pubsub)$/serve/' . > /tmp/tf.log 2>&1 || rc=1
grep -E '^ *--- |^ok|^FAIL|Error' /tmp/tf.log | cut -c1-250 | head -60
exit ${rc:-0}
