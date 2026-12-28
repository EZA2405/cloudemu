go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run 'TestServeWorkers/serve/cloudlogging-under-lock' ./cmd/cloudemu
