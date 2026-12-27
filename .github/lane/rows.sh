set -x
go build -o /tmp/cloudemu ./cmd/cloudemu
docker build -q -t cloudemu:local .
R='TestServeStateRoundTrip/.*/azure/(servicebus|eventgrid|kusto|eventhub|synapse|databricks|rg-delete-location|resources|deployments/what-if|managedcassandra/invoke-command)'
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "$R" ./cmd/cloudemu 2>&1 | grep -E '^ *--- (FAIL|SKIP)|^(ok|FAIL|PASS|panic)|_test.go' | cut -c1-300 | tail -40; test ${PIPESTATUS[0]} = 0
CLOUDEMU_IMAGE=cloudemu:local CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "$R" ./cmd/cloudemu 2>&1 | grep -E '^ *--- (FAIL|SKIP)|^(ok|FAIL|PASS|panic)|_test.go' | cut -c1-300 | tail -40; test ${PIPESTATUS[0]} = 0
