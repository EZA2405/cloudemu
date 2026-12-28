go build -o /tmp/ce ./cmd/cloudemu && CLOUDEMU_BIN=/tmp/ce go test -count=1 -v -timeout 25m ./cmd/cloudemu -run 'TestServeEnforceAuth/azure/|TestServeScope/azure/|TestServeStateRoundTrip//azure/acr/'
