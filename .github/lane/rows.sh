go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run '(?i)databricks|TestServeScope/azure|golden' ./cmd/cloudemu ./persist
