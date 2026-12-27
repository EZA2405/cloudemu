go build -o /tmp/cloudemu ./cmd/cloudemu
az version
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run '^TestCLIRestart$/^az-(eventhubs-namespace|synapse-workspace|servicebus-namespace)$'
