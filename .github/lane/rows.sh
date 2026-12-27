go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestServeAPIVersion|TestCLI/CL4|TestServeEnforceAuth|TestServeRouter'
git worktree add /tmp/b 763868ec9
cd /tmp/b && go test -count=1 ./cmd/cloudemu -run TestServeWireErrors
cd /tmp/b && go test -count=1 ./internal/coveragegen ./internal/servetest/runcheck
git worktree add /tmp/s 3341a4211
cd /tmp/s && go test -count=1 ./server/wire ./server/wire/azurearm
