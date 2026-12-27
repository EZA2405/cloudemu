set -o pipefail
export CLOUDEMU_LEG=other CLOUDEMU_HEAVY=1
R=$PWD; T=${RUNNER_TEMP:-/tmp}; rc=0
show() { jq -njR '[inputs | fromjson? | objects] as $ev | ($ev | map(select(.Action == "fail") | [.Package, .Test])) as $failed | $ev[] | select(.Action == "build-output" or (.Action == "output" and ([.Package, .Test] | IN($failed[])))) | .Output' "$1" | tail -150; }
go build -o /tmp/cloudemu ./cmd/cloudemu; export CLOUDEMU_BIN=/tmp/cloudemu
CLOUDEMU_REQUIRE_TOOLS=aws,kubectl,az,gcloud go test -count=1 -json -timeout 25m ./cmd/cloudemu ./internal/servetest > $T/binary.json || { rc=1; show $T/binary.json; }
go run ./internal/servetest/runcheck -rows "realuser-binary/other" $T/binary.json || rc=1
echo "== binary done rc $rc"
docker build -q -t cloudemu:ci . && docker build -q -t cloudemu-engines:ci -f contrib/server/Dockerfile . || rc=1
export CLOUDEMU_IMAGE=cloudemu:ci CLOUDEMU_ENGINES_IMAGE=cloudemu-engines:ci
CLOUDEMU_REQUIRE_TOOLS=docker,aws,kubectl,az,gcloud go test -count=1 -json -timeout 25m ./cmd/cloudemu ./internal/servetest > $T/image.json || { rc=1; show $T/image.json; }
go run ./internal/servetest/runcheck -rows "realuser-image/other" $T/image.json || rc=1
echo "== image done rc $rc"
exit $rc
