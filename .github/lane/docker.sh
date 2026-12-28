set +e
ROOT=$PWD; W=$(mktemp -d); FAILS=0
export AWS_EC2_METADATA_DISABLED=true AWS_PAGER="" CLOUDSDK_CONFIG=$W/gcloud CLOUDSDK_CORE_DISABLE_PROMPTS=1 KUBECONFIG=$W/kubeconfig CHECKPOINT_DISABLE=1
export AWS_CONFIG_FILE=$W/none AWS_SHARED_CREDENTIALS_FILE=$W/none
# snip FILE LINE: the fenced block that starts at LINE, as a reader copies it
snip() { awk -v n="$2" 'NR==n{on=1;next} on&&/^ *```/{exit} on{print}' "$ROOT/$1"; }
# run LABEL FILE: run a block with bash -e, show the end of its output
run() { local o=$W/out rc; ( cd "${DIR:-$W}" && timeout "${T:-120}" bash -eo pipefail "$2" ) > "$o" 2>&1 < /dev/null; rc=$?
  if [ $rc = "${WANT:-0}" ]; then echo "ok    $1"; else echo "BAD($rc) $1"; FAILS=$((FAILS+1)); fi; tail -n "${N:-4}" "$o" | cut -c1-260 | sed 's/^/      | /'; return $rc; }
# t FILE LINE [sed]: run a documented block, placeholders filled in by sed
t() { snip "$1" "$2" | sed -E "${3:-;}" > "$W/s.sh"; [ -s "$W/s.sh" ] || { echo "BAD empty block $1:$2"; FAILS=$((FAILS+1)); return; }; run "$1:$2" "$W/s.sh"; }
c() { printf '%s\n' "$1" > "$W/c.sh"; run "$1" "$W/c.sh"; }
off() { export HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 NO_PROXY=127.0.0.1,localhost,.localhost no_proxy=127.0.0.1,localhost,.localhost; }
on() { unset HTTPS_PROXY HTTP_PROXY https_proxy http_proxy; }
up() { ( cd "${DIR:-$W}" && exec "$@" ) > "$W/serve.log" 2>&1 & SP=$!; for _ in $(seq 100); do curl -s -o /dev/null "http://127.0.0.1:${PT:-4566}/_cloudemu/health" && return; sleep .3; done; echo "BAD server did not start: $*"; tail -5 "$W/serve.log"; FAILS=$((FAILS+1)); }
down() { kill -INT $SP; wait $SP 2>/dev/null; }
end() { echo "FAILS=$FAILS"; exit $((FAILS>0)); }
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_REGION=us-east-1
echo "## images"
T=1500 N=2 c "cd $ROOT && $(snip CONTRIBUTING.md 63 | head -1)"
T=1500 N=2 c "cd $ROOT && $(snip contrib/server/README.md 111)"
for i in cloudemu/cloudemu:latest ghcr.io/stackshy/cloudemu:latest; do docker tag cloudemu:local $i; done
docker tag cloudemu-server ghcr.io/stackshy/cloudemu:engines
BIN=/tmp/cloudemu; go build -o $BIN ./cmd/cloudemu; sudo ln -sf $BIN /usr/local/bin/cloudemu
echo "## documented docker commands, both images, every port from the host"
T=1500 N=30 c "cd $ROOT && CLOUDEMU_REQUIRE_TOOLS=docker CLOUDEMU_IMAGE=cloudemu:local CLOUDEMU_ENGINES_IMAGE=cloudemu-server CLOUDEMU_BIN=$BIN go test -v -count=1 -run 'TestDockerDocumentedCommands' ./cmd/cloudemu 2>&1 | grep -E '^ *---|^(ok|FAIL)|Error'"
T=1500 N=8 c "cd $ROOT && CLOUDEMU_IMAGE=cloudemu:local CLOUDEMU_BIN=$BIN go test -count=1 -run 'TestServeStateRoundTrip' ./cmd/cloudemu"
echo "## as written, with the ports the page publishes"
d() { local n=$1 l=$2 port; snip "$n" "$l" | sed 's/^docker run/docker run -d --name dt/;s/^  *docker run/docker run -d --name dt/' > $W/s.sh; docker rm -f dt >/dev/null 2>&1; T=60 N=1 run "$n:$l" $W/s.sh; sleep "${S:-6}"
 for port in $(docker port dt | sed 's/.*://' | sort -u); do case $port in 4568|4570) u=https;; *) u=http;; esac; echo "      | :$port $(curl -sk -o /dev/null -w '%{http_code}' $u://127.0.0.1:$port/_cloudemu/health)"; done; docker logs dt 2>&1 | grep -A6 '^engines'; }
d README.md 39; d docs/getting-started.md 7; d docs/persistence.md 45
docker exec dt true 2>/dev/null; aws --endpoint-url http://127.0.0.1:4566 s3 mb s3://v; docker stop -t 60 dt >/dev/null; d docs/persistence.md 45; c 'aws --endpoint-url http://127.0.0.1:4566 s3 ls | grep v'; docker rm -f dt >/dev/null; docker volume rm cloudemu-data >/dev/null
d contrib/server/README.md 21; d docs/real-engines.md 5; S=25 d docs/real-engines.md 32; S=25 d contrib/server/README.md 28
docker rm -f dt >/dev/null; T=60 t contrib/server/README.md 95; docker volume rm cloudemu-data >/dev/null
echo "## finding 6: engines, ports published to the host"
snip contrib/server/README.md 13 | sed 's/docker run --rm/docker run -d --name dt -p 5432:5432 -p 30000-30100:30000-30100/' > $W/s.sh; N=1 run "engines with 5432" $W/s.sh; sleep 20
export AWS_ENDPOINT_URL=http://127.0.0.1:4566
aws rds create-db-instance --db-instance-identifier d --engine postgres --db-instance-class db.t3.micro --allocated-storage 20 --master-username ada --master-user-password secret123 --db-name app >/dev/null; sleep 5
aws rds describe-db-instances --query 'DBInstances[0].Endpoint'
PGPASSWORD=secret123 PGCONNECT_TIMEOUT=5 psql "host=127.0.0.1 port=5432 user=ada dbname=app sslmode=disable" -Atc "select 42" 2>&1 | head -3 | sed 's/^/      | from the host: /'
docker run --rm --network container:dt -e PGPASSWORD=secret123 postgres:16-alpine psql "host=127.0.0.1 port=5432 user=ada dbname=app sslmode=disable" -Atc "select 42" 2>&1 | tail -1 | sed 's/^/      | in the container network: /'
aws elasticache create-cache-cluster --cache-cluster-id r --engine redis --cache-node-type cache.t3.micro --num-cache-nodes 1 >/dev/null; aws elasticache describe-cache-clusters --show-cache-node-info --query 'CacheClusters[0].CacheNodes[0].Endpoint'
docker rm -f dt >/dev/null; unset AWS_ENDPOINT_URL
echo "## local-dev in compose"
T=300 N=12 DIR=$ROOT/examples/local-dev c 'docker compose up --build -d; sleep 25; docker compose logs python-app; docker compose down'
echo "## testcontainers"
{ echo 'package cloudemu_test'; snip contrib/testcontainers/README.md 9; echo 'var myFixtures = map[string]any{"buckets": []any{map[string]any{"name": "x"}}}'; } | sed 's/endpoint, _ :=/endpoint, _ :=/;s|^    // give endpoint.*|    t.Log(endpoint)|;s/^\( *\)ctr\.\(Reset\|Seed\)(\([^)]*\)).*/\1if err := ctr.\2(\3); err != nil { t.Fatal(err) }/' > contrib/testcontainers/doctry_test.go
T=900 N=8 c "cd $ROOT/contrib/testcontainers && go test -v -count=1 -run 'TestMyApp' ."; rm contrib/testcontainers/doctry_test.go
end
