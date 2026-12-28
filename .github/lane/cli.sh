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
go build -o /tmp/cloudemu ./cmd/cloudemu && sudo ln -sf /tmp/cloudemu /usr/local/bin/cloudemu; off
up cloudemu serve --enforce-auth --admin-token devtoken
N=1 t docs/auth.md 60 's/^curl/curl -fsS/'
c 'export GOOGLE_APPLICATION_CREDENTIALS=$PWD/key.json; gcloud auth activate-service-account --key-file=key.json && gcloud auth print-access-token | head -c 20'
t docs/auth.md 150 's/^curl/curl -fsS/'
down
up cloudemu serve; export AWS_ENDPOINT_URL=http://127.0.0.1:4566
c 'aws s3api create-bucket --bucket eu-docs --region eu-west-1 --create-bucket-configuration LocationConstraint=eu-west-1 >/dev/null; aws s3api get-bucket-location --bucket eu-docs'
echo "## group-name filter with a wildcard"
aws ec2 create-security-group --group-name terraform-1 --description d >/dev/null
for v in terraform-1 'terraform-*'; do echo "$v: $(aws ec2 describe-security-groups --filters "Name=group-name,Values=$v" --query 'length(SecurityGroups)')"; done
aws ec2 create-tags --resources $(aws ec2 describe-security-groups --query 'SecurityGroups[0].GroupId' --output text) --tags Key=Name,Value=abc; echo "tag a*: $(aws ec2 describe-security-groups --filters 'Name=tag:Name,Values=a*' --query 'length(SecurityGroups)')"
echo "## finding 2 with data"
for r in us-east-1 eu-west-1; do aws configservice put-resource-config --resource-type My::Own::Thing --schema-version-id 00000001 --resource-id x-$r --configuration '{}' --region us-east-1; done
aws configservice select-resource-config --expression "SELECT resourceId WHERE resourceType = 'My::Own::Thing'" --query Results
aws configservice select-resource-config --expression "SELECT resourceId WHERE resourceType = 'My::Own::Thing' AND resourceId = 'x-us-east-1'" --query Results
echo "## finding 4: states every 15 s"
for p in 10 60; do aws cloudwatch put-metric-alarm --alarm-name q$p --namespace M --metric-name L$p --statistic Maximum --period $p --evaluation-periods 1 --threshold 100 --comparison-operator GreaterThanThreshold; aws cloudwatch put-metric-data --namespace M --metric-name L$p --value 1; done
for i in $(seq 0 15 420); do echo "$i s: $(aws cloudwatch describe-alarms --query 'MetricAlarms[].[AlarmName,StateValue]' --output text | tr '\n\t' '  ')"; sleep 14; done | awk '{k=$0; sub(/^[0-9]+ s: /,"",k); if(k!=l) print; l=k}'
snip docs/chaos.md 62 | sed -n 1,2p > /dev/null
down
on; python3 -m venv $W/v && . $W/v/bin/activate && pip -q install boto3; off
up cloudemu serve; { echo 'import boto3'; snip docs/integration.md 30; echo 's3.create_bucket(Bucket="photos"); print(len(s3.list_buckets()["Buckets"]))'; } > $W/q.py; c "env -u AWS_ENDPOINT_URL python q.py"; down
c "cloudemu serve --persist --state-file ./state.json & sleep 5; $(snip docs/persistence.md 81 | tr '\n' ';') kill %1; wait; ls"
end
