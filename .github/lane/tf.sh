go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m -run 'TestTerraformLifecycle/^basic-enforce-auth$' .
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 ./cmd/cloudemu -run TestServeEnforceAuth/
go run ./internal/compatgen
