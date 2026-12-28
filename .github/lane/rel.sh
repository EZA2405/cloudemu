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
sudo rm -rf /usr/share/dotnet /usr/local/lib/android /opt/ghc /opt/hostedtoolcache/CodeQL; df -h / | tail -1
go install github.com/goreleaser/goreleaser/v2@latest
T=600 c "cd $ROOT && go run github.com/goreleaser/goreleaser/v2@latest check"
( while sleep 30; do echo "mem $(free -m | awk '/Mem/{print $7}') disk $(df -m / | awk 'END{print $4}')"; done ) & M=$!
echo "with --parallelism 1, the machine is small"
T=3000 N=12 c "cd $ROOT && GOFLAGS=-p=2 go run github.com/goreleaser/goreleaser/v2@latest release --snapshot --clean --skip=publish --parallelism 1"
kill $M; ls dist | head -20
end
