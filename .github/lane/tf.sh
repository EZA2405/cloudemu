go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=aws-serve go test -count=1 -parallel 4 -timeout 40m -run TestTerraformLifecycle .
