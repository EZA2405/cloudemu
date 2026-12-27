export CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=aws-serve TF_PLUGIN_CACHE_DIR=$PWD/.tf-plugin-cache
R=$PWD; T=${RUNNER_TEMP:-/tmp}; rc=0; mkdir -p $TF_PLUGIN_CACHE_DIR
go build -o /tmp/cloudemu ./cmd/cloudemu; export CLOUDEMU_BIN=/tmp/cloudemu
cd contrib/terraform
go test -count=1 -json -parallel 4 -timeout 45m . > $T/tf-aws-serve.json || { rc=1; jq -r 'select(.Action=="output" and .Test!=null)|.Output' $T/tf-aws-serve.json | grep -E "FAIL|Error|_test.go" | head -80; }
cd $R; go run ./internal/servetest/runcheck -rows "terraform/aws-serve" $T/tf-aws-serve.json || rc=1
echo "== tf aws-serve rc $rc"; exit $rc
