set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
set +e
CLOUDEMU_LEG=other CLOUDEMU_HEAVY=1 CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run 'TestCLINet' ./cmd/cloudemu | grep -E '^ *--- |^ok|FAIL|net_test'; a=${PIPESTATUS[0]}
CLOUDEMU_LEG=aws CLOUDEMU_HEAVY=1 CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run 'TestCLINet' ./cmd/cloudemu | grep -E '^ *--- |^ok|FAIL|net_test'; b=${PIPESTATUS[0]}
CLOUDEMU_LEG=azure CLOUDEMU_HEAVY=1 CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run 'TestServeStateRoundTrip' ./cmd/cloudemu | grep -E 'vnet|virtualmachines|^ok|FAIL'; c=${PIPESTATUS[0]}
exit $((a+b+c))
