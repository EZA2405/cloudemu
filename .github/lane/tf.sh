set +e
export CLOUDEMU_REQUIRE_TOOLS=tofu CLOUDEMU_TF_LEG=azure TF_PLUGIN_CACHE_DIR=/tmp/pc; mkdir -p /tmp/pc
go build -o /tmp/cloudemu ./cmd/cloudemu; export CLOUDEMU_BIN=/tmp/cloudemu
(cd contrib/server && go test -count=1 . 2>&1 | grep -v '^=== ' | tail -40; exit ${PIPESTATUS[0]}); a=$?
(cd contrib/terraform && go test -count=1 -json -parallel 4 -timeout 40m . > /tmp/tf.json); b=$?
go run ./internal/servetest/runcheck -rows terraform/azure /tmp/tf.json; c=$?
grep -E '"Action":"fail"' /tmp/tf.json | head -20
grep -E 'Error:|Error Trace|--- FAIL' /tmp/tf.json | cut -c1-500 | head -40
echo "server $a tf $b rows $c"; [ $a$b$c = 000 ]
