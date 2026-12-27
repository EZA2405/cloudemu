go build -o /tmp/cloudemu ./cmd/cloudemu
docker build -q -t cloudemu:local .
export CLOUDEMU_BIN=/tmp/cloudemu
run() {
  go test -count=1 -v -run "$1" ./cmd/cloudemu > /tmp/out.txt 2>&1 || { tail -40 /tmp/out.txt; exit 1; }
  echo "ROWS $2: pass=$(grep -cE '^ +--- PASS' /tmp/out.txt || true) skip=$(grep -cE '^ +--- SKIP' /tmp/out.txt || true)"
  grep -E '^ +--- (PASS|SKIP): .*/azure/' /tmp/out.txt | awk '{print $2,$3}' | sort -u | cut -c1-200
}
for img in "" cloudemu:local; do
  export CLOUDEMU_IMAGE=$img
  [ -n "$img" ] || unset CLOUDEMU_IMAGE
  run 'TestServeStateRoundTrip/.*/azure/deployments/what-if' "deployments image=$img"
  run 'TestServeStateRoundTrip/.*/azure/managedcassandra/invoke-command' "cassandra image=$img"
  run 'TestServeStateRoundTrip/.*/azure/(servicebus|eventgrid|kusto|eventhub|synapse|databricks|rg-delete-location|resources)' "others image=$img"
done
