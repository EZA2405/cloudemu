set -x
export CLOUDEMU_HEAVY=1 CLOUDEMU_LEG=aws CLOUDEMU_REQUIRE_TOOLS=aws,kubectl,az,gcloud
go build -o /tmp/cloudemu ./cmd/cloudemu
set +e
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -json -timeout 25m ./cmd/cloudemu ./internal/servetest > /tmp/b.json
go run ./internal/servetest/runcheck -rows realuser-binary/aws /tmp/b.json; r=$?
grep '"Action":"fail"' /tmp/b.json | cut -c1-200 | head -30
if [ -n "image" ]; then docker build -q -t cloudemu:ci . && CLOUDEMU_IMAGE=cloudemu:ci go test -count=1 -json -timeout 25m -run 'TestServeKinesisSubscription|TestServeStateRoundTrip' ./cmd/cloudemu > /tmp/i.json; i=$?
 grep '"Action":"\(fail\|skip\)"' /tmp/i.json | cut -c1-200 | head; grep -c '"Action":"pass"' /tmp/i.json; [ $i = 0 ] || r=1; fi
exit $r
