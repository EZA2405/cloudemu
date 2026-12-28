go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=8 -timeout 10m -v -run 'TestPersistRestartPolicy/P08a' ./cmd/cloudemu
go test -count=1 ./providers/gcp/vpc
