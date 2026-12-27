go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run '^TestCLIRestart$/^gcloud-'
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run '^TestServeStateRoundTrip$/.*/^gcp$/^(serviceusage|operation)$/^service'
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run TestGoldenStateRestores
