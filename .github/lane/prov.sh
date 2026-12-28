set +e; set +o pipefail
go generate ./... >/tmp/gen.log 2>&1
go test -count=1 ./providers/azure/... ./services/compute/... ./services/dns/... ./services/resourcegroups/... ./services/subscriptions/... . 2>&1 | grep -v '^ok\|no test files\|^=== \|^ *--- PASS' | cut -c1-400 | head -120
true
