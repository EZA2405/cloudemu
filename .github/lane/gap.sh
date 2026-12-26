git worktree add /tmp/t ad5f7d80e440575c19a22a1f1b72fd88f2aff492
cd /tmp/t && go test -count=1 -v ./server/azure -run TestMissingAPIVersionOnUnknownPath
cd /tmp/t && go test -count=1 -v ./cmd/cloudemu -run TestServeAPIVersion
