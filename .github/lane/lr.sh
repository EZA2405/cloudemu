set +e
rc=0
golangci-lint run --timeout=20m --new-from-rev=origin/arch/pr2 ./... > /tmp/l 2>&1 || rc=1
tail -50 /tmp/l | cut -c1-240
go test -race -count=1 -timeout 30m ./providers/azure/eventgrid ./server/azure/eventgrid ./server/azure/resourcegroups ./server/azure/operations ./providers/azure/resourcegroups ./providers/azure ./providers/operations ./providers/kubernetes ./providers/azure/tablestorage ./server/gcp/lro ./internal/ociwork ./internal/k8spki ./providers/aws/eks ./providers/oci/... > /tmp/r 2>&1 || rc=1
grep -v '^ok' /tmp/r | cut -c1-300 | tail -40; grep -c '^ok' /tmp/r
exit $rc
