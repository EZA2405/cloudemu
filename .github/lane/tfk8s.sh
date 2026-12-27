export CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=k8s TF_PLUGIN_CACHE_DIR=$PWD/.tf-plugin-cache
R=$PWD; T=${RUNNER_TEMP:-/tmp}; rc=0; mkdir -p $TF_PLUGIN_CACHE_DIR
go build -o /tmp/cloudemu ./cmd/cloudemu; export CLOUDEMU_BIN=/tmp/cloudemu
cd contrib/terraform
go test -count=1 -json -parallel 4 -timeout 45m . > $T/tf-k8s.json || { rc=1; jq -r 'select(.Action=="output" and .Test!=null)|.Output' $T/tf-k8s.json | grep -E "FAIL|Error|_test.go" | head -80; }
cd $R; go run ./internal/servetest/runcheck -rows "terraform/k8s" $T/tf-k8s.json || rc=1
echo "== tf k8s rc $rc"; exit $rc
