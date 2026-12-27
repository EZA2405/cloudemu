set +e
export CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=azure TF_PLUGIN_CACHE_DIR=/tmp/pc; mkdir -p /tmp/pc
go build -o /tmp/cloudemu ./cmd/cloudemu; export CLOUDEMU_BIN=/tmp/cloudemu
(cd contrib/terraform && go test -count=1 -json -parallel 4 -timeout 40m . > /tmp/tf.json); b=$?
go run ./internal/servetest/runcheck -rows terraform/azure /tmp/tf.json; c=$?
grep -E 'Error:|Error Trace|--- FAIL' /tmp/tf.json | cut -c1-500 | head -40
jq -r 'select(.Test and (.Test|test("cosmosdb/serve/")) and (.Action=="pass" or .Action=="fail"))|.Action+" "+.Test' /tmp/tf.json
echo "tf $b rows $c"; [ $b$c = 00 ]
