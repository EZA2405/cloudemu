set -e -o pipefail
lscpu | grep "Model name"
go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_HEAVY=1
for i in 1 2 3; do CLOUDEMU_SCALE=1 go test -count=1 -v -timeout 25m -run '^TestServeScale$/^J09$' ./cmd/cloudemu | grep -E '^ *---|^ok|^FAIL|J09:'; done
CLOUDEMU_SCALE=1 go test -count=1 -v -timeout 25m -run '^TestServeScale$' ./cmd/cloudemu | grep -E '^ *---|^ok|^FAIL|J[0-9]+.*:'
go test -count=1 -v -timeout 30m -run 'Persist|Snapshot|Restore|GoldenState|Writes|RoundTrip' ./cmd/cloudemu | grep -E '^--- |^ *--- FAIL|^ok|^FAIL'
