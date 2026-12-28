cd contrib/terraform && go test -count=1 -timeout 40m -run 'TestTerraformLifecycle/gcp-' .
go test -count=1 -timeout 30m ./cmd/cloudemu .
go run ./internal/compatgen
