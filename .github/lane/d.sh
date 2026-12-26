go generate ./...
git diff --exit-code
go run ./internal/compatgen
git diff --exit-code docs/compat
cd contrib/terraform && go test -count=1 -timeout 40m -run 'TestTerraformLifecycle/^(basic-enforce-auth|azure-core)$' .
