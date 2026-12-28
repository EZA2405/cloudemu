go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 40m ./cmd/cloudemu -run 'TestServeContainers|TestServeEnforceAuth/oci'
