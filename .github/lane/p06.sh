go build -race -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=5 -timeout 25m ./cmd/cloudemu -run 'TestPersistRestorePolicy|TestPersistRestartPolicy'
