set -o pipefail
go build -o /tmp/cloudemu ./cmd/cloudemu
which aws az gcloud kubectl docker || true
go test -c -o /dev/null ./cmd/cloudemu; go test -c -o /dev/null ./internal/servetest
for leg in aws-state aws; do
t=$SECONDS; CLOUDEMU_LEG=$leg CLOUDEMU_HEAVY=1 CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=aws,kubectl,az,gcloud go test -count=1 -json -timeout 30m ./cmd/cloudemu ./internal/servetest > /tmp/$leg.json; rc=$?
echo "TIME $((SECONDS-t))s rc=$rc binary $leg"; go run ./internal/servetest/runcheck -rows realuser-binary/$leg /tmp/$leg.json; echo "runcheck rc=$?"
done
docker build -q -t cloudemu:ci . && docker build -q -t cloudemu-engines:ci -f contrib/server/Dockerfile .
for leg in aws-state aws; do
t=$SECONDS; CLOUDEMU_IMAGE=cloudemu:ci CLOUDEMU_ENGINES_IMAGE=cloudemu-engines:ci CLOUDEMU_LEG=$leg CLOUDEMU_HEAVY=1 CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_REQUIRE_TOOLS=docker,aws,kubectl,az,gcloud go test -count=1 -json -timeout 30m ./cmd/cloudemu ./internal/servetest > /tmp/$leg.json; rc=$?
echo "TIME $((SECONDS-t))s rc=$rc image $leg"; go run ./internal/servetest/runcheck -rows realuser-image/$leg /tmp/$leg.json; echo "runcheck rc=$?"
done
