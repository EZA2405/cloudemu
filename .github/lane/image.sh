docker build -q -t cloudemu:local . || exit 1
CLOUDEMU_LEG=other CLOUDEMU_HEAVY=1 CLOUDEMU_IMAGE=cloudemu:local go test -count=1 -v -run 'TestCLINet' ./cmd/cloudemu | grep -E '^ *--- |^ok|FAIL|net_test'; a=${PIPESTATUS[0]}
CLOUDEMU_LEG=azure CLOUDEMU_HEAVY=1 CLOUDEMU_IMAGE=cloudemu:local go test -count=1 -v -run 'TestServeStateRoundTrip//azure/vnet' ./cmd/cloudemu | grep -E '^ *--- |^ok|FAIL'; b=${PIPESTATUS[0]}
go test -count=1 -run TestGoldenStateRestores ./cmd/cloudemu; c=$?
go run ./internal/compatgen; d=$?; git status --short
go test -count=1 -run Effective ./server/gcp/vpc; e=$?
exit $((a+b+c+d+e))
