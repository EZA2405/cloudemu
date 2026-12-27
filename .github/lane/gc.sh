go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run '^TestCLIRestart$/^gcloud-functions-deploy$'
cd contrib/terraform && CLOUDEMU_TF_LEG=gcp go test -count=1 -v -timeout 40m -run "^TestTerraformLifecycle$/^gcp-serviceusage$" .
for t in linux/amd64 linux/arm64 darwin/amd64 darwin/arm64 windows/amd64 windows/arm64; do CGO_ENABLED=0 GOOS="${t%/*}" GOARCH="${t#*/}" go build -o /dev/null ./cmd/cloudemu || exit 1; done
