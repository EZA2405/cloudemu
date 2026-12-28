golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./internal/... ./cmd/cloudemu ./providers/gcp/... ./providers/oci/... ./server/oci/... ./server/gcp/... ./server/wire/... ./seed/...
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 40m -run 'TestServeContainers|TestServeStateRoundTrip|TestServeEnforceAuth|TestCLINet|Golden|WireErrors' ./cmd/cloudemu
cd contrib/terraform && go vet .
