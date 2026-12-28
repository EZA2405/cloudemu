go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
CLOUDEMU_LEG=other CLOUDEMU_HEAVY=1 CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run 'TestCLINet' ./cmd/cloudemu | grep -E '^ *--- |^ok|FAIL|verdict'
