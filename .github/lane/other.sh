go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run '^TestCLI$/^CL2$'
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run '^TestCLIRestart$/^gcloud-functions-deploy$'
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run '^TestServeStateRoundTrip$/.*/^aws$/^(kms|cloudtrail)$'
