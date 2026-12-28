go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestServeWorkers/serve/cloudlogging-under-lock' ./cmd/cloudemu
docker build -q -t cloudemu:local .
CLOUDEMU_IMAGE=cloudemu:local go test -count=1 -v -run 'TestServeWorkers/serve/cloudlogging-under-lock' ./cmd/cloudemu
golangci-lint run --timeout=9m --new-from-rev=HEAD~1 ./cmd/cloudemu
go test -count=1 ./internal/archguard
