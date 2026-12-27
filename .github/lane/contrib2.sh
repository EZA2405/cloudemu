docker build -t cloudemu:ci .
(cd contrib/testcontainers && go build ./... && go vet ./... && CLOUDEMU_TEST_IMAGE=cloudemu:ci go test -count=1 ./...)
(cd contrib/dockerengine && go build ./... && go vet ./... && go test -count=1 -timeout 40m ./...)
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_SCALE=1 CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run 'TestServeScale/^(J01|J03|J04-blob|J04-gcs|J05)$' ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestServeMetrics|TestServeStateRoundTrip//aws/(s3|cloudwatch)|TestGoldenStateRestores' ./cmd/cloudemu
