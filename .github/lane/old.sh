git stash -q 2>/dev/null; git show 4aa9dcf71:cmd/cloudemu/persist_restart_test.go > cmd/cloudemu/persist_restart_test.go
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=8 -timeout 10m -v -run 'TestPersistRestartPolicy/P08a' ./cmd/cloudemu
