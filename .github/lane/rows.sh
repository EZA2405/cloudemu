go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 40m ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 60m -v -run 'TestGuard|TestServicesHave|TestEveryFixture|TestTerraformLifecycle/^(gcp-.*|oci-.*)$' . 2>&1 | grep -E "^ {0,8}--- |FAIL|_test.go:|Error"
