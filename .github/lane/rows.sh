go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=20m -run 'TestServeStateRoundTrip//(gcp|azure)' ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestGoldenStateRestores|TestServeContainers|TestServeScope' ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestCLI$/^CL5$|TestCLIRestart/gcloud' ./cmd/cloudemu
