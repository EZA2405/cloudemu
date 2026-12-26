git worktree add /tmp/base 3869f81715e744a18f149394cb9e119d3f16d966
cd /tmp/base && go test -count=1 ./persist -run TestGuardFormatBump
cd /tmp/base && go run ./internal/compatgen && git diff --exit-code docs/compat
cd /tmp/base && go build -o /tmp/cloudemu-base ./cmd/cloudemu
cd /tmp/base/contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu-base go test -count=1 -timeout 40m . -run 'TestTerraformLifecycle/^(gcp-services|azure-containers-events)$' -v
