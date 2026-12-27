go build -o /tmp/cloudemu ./cmd/cloudemu
cd contrib/terraform && CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_TF_LEG=gcp go test -count=1 -timeout=40m -run 'TestTerraformLifecycle/gcp' -v .
