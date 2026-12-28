go generate . >/dev/null 2>&1; go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=aws-serve CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -parallel 4 -timeout 50m .
