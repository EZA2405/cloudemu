export CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=oci TF_PLUGIN_CACHE_DIR=$PWD/.tf-plugin-cache
R=$PWD; T=${RUNNER_TEMP:-/tmp}; rc=0; mkdir -p $TF_PLUGIN_CACHE_DIR
go build -o /tmp/cloudemu ./cmd/cloudemu; export CLOUDEMU_BIN=/tmp/cloudemu
cd contrib/terraform
go test -count=1 -json -parallel 4 -timeout 45m . > $T/tf-oci.json || { rc=1; jq -r 'select(.Action=="output" and .Test!=null)|.Output' $T/tf-oci.json | grep -E "FAIL|Error|_test.go" | head -80; }
cd $R; go run ./internal/servetest/runcheck -rows "terraform/oci" $T/tf-oci.json || rc=1
echo "== tf oci rc $rc"; exit $rc
