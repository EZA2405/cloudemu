go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeMetrics|TestServeScale/^(J01|J03)$|TestServeStateRoundTrip//aws/s3|TestServeManagementEvents'
