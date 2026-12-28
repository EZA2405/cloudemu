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
go build -o /tmp/cloudemu ./cmd/cloudemu && sudo ln -sf /tmp/cloudemu /usr/local/bin/cloudemu
echo "## install"
c 'curl -fsSL -o /dev/null https://raw.githubusercontent.com/stackshy/cloudemu/HEAD/install.sh && echo there'
c 'curl -fsSL https://pypi.org/pypi/cloudemu/json | jq -r .info.version'
c 'curl -fsSL https://registry.npmjs.org/cloudemu | jq -r ".\"dist-tags\".latest"'
c 'curl -fsSL https://raw.githubusercontent.com/stackshy/homebrew-tap/HEAD/Formula/cloudemu.rb -o /dev/null || curl -fsSL https://raw.githubusercontent.com/stackshy/homebrew-tap/HEAD/Casks/cloudemu.rb | head -3'
c 'curl -fsSL https://proxy.golang.org/github.com/stackshy/cloudemu/v2/@latest'
for i in cloudemu/cloudemu:latest ghcr.io/stackshy/cloudemu:latest ghcr.io/stackshy/cloudemu:engines; do c "docker manifest inspect $i | head -3"; done
off
echo "## persistence, daemon"
c 'cloudemu doctor'; c 'cloudemu doctor --host 0.0.0.0'; c 'cloudemu serve -h 2>&1 | head -3'
N=6 t docs/persistence.md 5
t docs/persistence.md 60 's/^# run.*/aws --endpoint-url http:\/\/localhost:4566 s3 rb s3:\/\/photos/'
c 'aws --endpoint-url http://localhost:4566 s3 ls s3://photos'
t docs/persistence.md 81
t docs/persistence.md 90
N=12 c 'cloudemu status'
c 'timeout 2 cloudemu logs -f || [ $? = 124 ]'
t README.md 45
export AWS_ENDPOINT_URL=http://127.0.0.1:4566
aws s3 rb s3://demo --force >/dev/null
N=6 t docs/getting-started.md 19
t docs/getting-started.md 38
t docs/standalone-server.md 45
t docs/standalone-server.md 99
c 'curl -sk https://localhost:4568/ | head -c 200'
echo "## seed"
snip docs/standalone-server.md 119 > $W/fixtures.json
t docs/standalone-server.md 113; t docs/standalone-server.md 132
c 'aws s3 cp s3://app-data/config.yaml - ; aws secretsmanager get-secret-value --secret-id db-password --query SecretString; aws dynamodb scan --table-name users --query Count; aws ec2 describe-instances --query "length(Reservations[].Instances[])"'
echo "## features"
t docs/standalone-server.md 113
c "$(snip docs/features.md 7)"
t docs/features.md 17; t docs/features.md 26; t docs/features.md 163
N=6 c 'cloudemu cost'; c 'cloudemu cost --json | head -5'
aws s3 mb s3://photos >/dev/null; echo x > $W/cat.jpg
echo "## chaos"
t docs/chaos.md 5; c '! aws s3 ls'
c 'cloudemu chaos stop'
t docs/chaos.md 18 's/c-1 .*//'
WANT=254 t docs/chaos.md 33 '/^# An|^cloudemu inject (list|clear)/d'
c 'cloudemu inject list; cloudemu inject clear --native s3; cloudemu inject list'
ID=$(curl -s -X POST http://localhost:4566/_cloudemu/chaos -d '{"scenario":"outage","native":"sqs","duration":"5s"}'); echo "$ID" | head -c 200; echo
c 'cloudemu chaos stop'
curl -s -X POST http://localhost:4566/_cloudemu/reset
t docs/chaos.md 62
echo "## chain"
aws s3 rb s3://photos --force >/dev/null 2>&1
t docs/service-integrations.md 7
echo "## topology"
curl -s -X POST http://localhost:4566/_cloudemu/reset; 
VPC=$(aws ec2 create-vpc --cidr-block 10.0.0.0/16 --query Vpc.VpcId --output text)
A=$(aws ec2 create-subnet --vpc-id $VPC --cidr-block 10.0.1.0/24 --availability-zone us-east-1a --query Subnet.SubnetId --output text)
B=$(aws ec2 create-subnet --vpc-id $VPC --cidr-block 10.0.2.0/24 --availability-zone us-east-1b --query Subnet.SubnetId --output text)
SGW=$(aws ec2 create-security-group --group-name web --description w --vpc-id $VPC --query GroupId --output text)
SGD=$(aws ec2 create-security-group --group-name db --description d --vpc-id $VPC --query GroupId --output text)
IW=$(aws ec2 run-instances --image-id ami-12345678 --instance-type t2.micro --subnet-id $A --security-group-ids $SGW --query 'Instances[0].InstanceId' --output text)
ID=$(aws ec2 run-instances --image-id ami-12345678 --instance-type t2.micro --subnet-id $B --security-group-ids $SGD --query 'Instances[0].InstanceId' --output text)
c "cloudemu net can-connect $IW $ID --port 5432 || true"
aws ec2 authorize-security-group-ingress --group-id $SGD --protocol tcp --port 5432 --cidr 10.0.1.0/24 >/dev/null
t docs/topology.md 29 "s/i-web/$IW/;s/i-db/$ID/"
t docs/topology.md 40 "s/i-web/$IW/;s/i-db/$ID/"
echo "## finding 7: deny-all network ACL on the db subnet, then ask again"
ACL=$(aws ec2 create-network-acl --vpc-id $VPC --query NetworkAcl.NetworkAclId --output text)
ASSOC=$(aws ec2 describe-network-acls --filters Name=association.subnet-id,Values=$B --query "NetworkAcls[0].Associations[?SubnetId=='$B'].NetworkAclAssociationId" --output text)
c "aws ec2 replace-network-acl-association --association-id $ASSOC --network-acl-id $ACL; cloudemu net can-connect $IW $ID --port 5432 --json"
echo "## known limit: security group used by an instance"
c "! aws ec2 delete-security-group --group-id $SGD"
echo "## s3 bucket config read-back"
aws s3 mb s3://cfg >/dev/null
c 'aws s3api put-bucket-policy --bucket cfg --policy "{\"Version\":\"2012-10-17\",\"Statement\":[]}"; aws s3api get-bucket-policy --bucket cfg; aws s3api create-bucket --bucket eu --region eu-west-1 --create-bucket-configuration LocationConstraint=eu-west-1 >/dev/null; aws s3api get-bucket-location --bucket eu'
echo "## kubernetes"
snip docs/kubernetes.md 5 | sed "s/<subnet A>/$A/;s/<subnet B>/$B/" > $W/s.sh; N=8 run docs/kubernetes.md:5 $W/s.sh
c 'kubectl logs deploy/web; kubectl top pods; kubectl auth can-i get pods'
echo "## ecr"
on; docker pull -q busybox >/dev/null; docker tag busybox my-image
N=6 t docs/standalone-server-reference.md 141
c 'aws ecr put-account-setting --name BLOB_MOUNTING --value ENABLED'
off
echo "## finding 1: bucket names"
for b in admin clusters detector invitation organization restapis services tags; do for x in "s3 mb s3://$b" "s3api put-object --bucket $b --key k --body $W/cat.jpg" "s3api list-objects-v2 --bucket $b" "s3api delete-object --bucket $b --key k" "s3 rb s3://$b"; do o=$(aws $x 2>&1) && r=ok || r="FAIL $(echo $o | cut -c1-140)"; [ "$r" = ok ] || echo "      | $x: $r"; done; done
echo "## finding 2: config select"
aws configservice select-resource-config --expression "SELECT resourceId WHERE resourceType = 'AWS::S3::Bucket'" --query 'length(Results)'
aws configservice select-resource-config --expression "SELECT resourceId WHERE resourceType = 'AWS::S3::Bucket' AND awsRegion = 'us-east-1'" 2>&1 | head -5
echo "## finding 4: alarm ages out (period 10 s)"
aws cloudwatch put-metric-alarm --alarm-name q --namespace M --metric-name L --statistic Maximum --period 10 --evaluation-periods 1 --threshold 100 --comparison-operator GreaterThanThreshold
aws cloudwatch put-metric-data --namespace M --metric-name L --value 1
c 'aws cloudwatch describe-alarms --alarm-names q --query "MetricAlarms[0].StateValue"; sleep 75; aws cloudwatch describe-alarms --alarm-names q --query "MetricAlarms[0].[StateValue,StateReason]"'
c 'cloudemu stop'; c 'cloudemu delete'
c 'cloudemu start --enforce-auth && cloudemu snapshot save x && cloudemu delete'
echo "## auth"
up cloudemu serve --enforce-auth --admin-token devtoken --providers aws,azure,gcp,oci
t docs/auth.md 21; t docs/auth.md 31
KEY=$(AWS_ACCESS_KEY_ID=AKIAADMIN00000000001 AWS_SECRET_ACCESS_KEY=adminsecret aws iam create-access-key --user-name bob --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)
WANT=254 c "export AWS_ACCESS_KEY_ID=${KEY%%	*} AWS_SECRET_ACCESS_KEY=${KEY##*	}; aws s3 ls; aws s3 ls s3://photos"
t docs/auth.md 60
c 'gcloud auth activate-service-account --key-file=key.json && gcloud auth print-access-token | head -c 20'
t docs/auth.md 150
openssl genrsa -out $W/k.pem 2048 2>/dev/null; openssl rsa -in $W/k.pem -pubout -out $W/oci_api_key_public.pem 2>/dev/null
snip docs/auth.md 83 | sed -n 1,3p > $W/s.sh; run "docs/auth.md:83 user" $W/s.sh
OU=$(curl -s "http://localhost:4571/20160918/users?compartmentId=ocid1.tenancy.oc1..aaaaaaaacloudemulocaltenancy" -H "Authorization: Bearer devtoken" | jq -r '.[]|select(.name=="admin").id')
snip docs/auth.md 83 | sed -n '5,$p' | sed "s/<user OCID>/$OU/" > $W/s.sh; run "docs/auth.md:83 key" $W/s.sh
sed -n 144,147p docs/standalone-server.md | grep '^curl' > $W/s.sh; run "standalone-server:144 reset" $W/s.sh
snip docs/standalone-server.md 153 > $W/f.json; c 'curl -fsS -X POST http://127.0.0.1:4566/_cloudemu/seed -H "Authorization: Bearer devtoken" --data @f.json'
down
echo "## oci"
up $(snip docs/oci-services.md 5 | sed 's/#.*//')
N=8 t docs/oci-services.md 11
T1=ocid1.tenancy.oc1..aaaaaaaacloudemulocaltenancy
echo "## finding 3: definedTags"
c "curl -s -X POST localhost:4571/20160918/vcns -H 'Content-Type: application/json' -d '{\"compartmentId\":\"$T1\",\"cidrBlock\":\"10.0.0.0/16\",\"definedTags\":{\"ns\":{\"k\":\"v\"}}}' | jq -c .definedTags; curl -s -X POST localhost:4571/20160918/compartments -H 'Content-Type: application/json' -d '{\"compartmentId\":\"$T1\",\"name\":\"c\",\"description\":\"d\",\"definedTags\":{\"ns\":{\"k\":\"v\"}}}' | jq -c .definedTags"
TOP=$(curl -s -X POST localhost:4571/20181201/topics -H 'Content-Type: application/json' -d "{\"compartmentId\":\"$T1\",\"name\":\"n\"}" | jq -r .topicId)
SUB=$(curl -s -X POST localhost:4571/20181201/subscriptions -H 'Content-Type: application/json' -d "{\"compartmentId\":\"$T1\",\"topicId\":\"$TOP\",\"protocol\":\"CUSTOM_HTTPS\",\"endpoint\":\"https://example.com/x\"}"); echo "$SUB" | cut -c1-400
SID=$(echo "$SUB" | jq -r .id); TOK=$(echo "$SUB" | jq -r '.. | .token? // .confirmationToken? // empty' 2>/dev/null | head -1)
snip docs/oci-services.md 135 | sed "s/<id>/$SID/;s/<token>/$TOK/;s/^curl/OCI=http:\/\/localhost:4571; curl -fsS/" > $W/s.sh; run docs/oci-services.md:135 $W/s.sh
down
up $(snip docs/oci-services.md 91); down; echo "ok    oci-services:91 starts"
echo "## serve variants"
up cloudemu serve --persist --state-file ./state.json; aws s3 mb s3://keep >/dev/null; down
up $(snip docs/persistence.md 39); c 'aws s3 ls | grep keep; ls state.json.d'; down
echo '{"schema":5,"providers":{}}' > $W/state.json; WANT=1 c 'cloudemu serve --persist --state-file ./state.json'
rm -rf $W/state.json*
up $(snip docs/kubernetes.md 50); down; echo "ok    kubernetes:50 starts"
up cloudemu serve --k8s-nodes 4 --latency 20ms --endpoints-file cloudemu.json; N=8 c 'cat cloudemu.json'; down
mkdir -p $W/fixtures; cp $W/fixtures.json $W/fixtures/; up cloudemu serve --init-dir ./fixtures; c 'aws s3 ls | grep app-data'; down
up $(snip docs/features.md 182 | sed -n 1p | sed 's/#.*//'); aws s3 mb s3://vcr; down
up $(snip docs/features.md 182 | sed -n 2p | sed 's/#.*//'); c 'aws s3 mb s3://vcr'; WANT=254 c 'aws sqs list-queues'; down
up cloudemu serve
echo "## contrib python, local-dev, integration"
t docs/integration.md 92
on; python3 -m venv $W/v && . $W/v/bin/activate && pip -q install boto3 pytest 2>&1 | tail -1
off; ( unset AWS_ENDPOINT_URL; snip contrib/python/README.md 16 > $W/p.py; c "python p.py" )
( snip docs/integration.md 29 > $W/q.py; printf 'import boto3\n%s\ns3.create_bucket(Bucket="q"); print(len(s3.list_buckets()["Buckets"]))\n' "$(cat $W/q.py)" > $W/q.py; c "env -u AWS_ENDPOINT_URL python q.py"
  { echo 'import boto3'; snip README.md 103 | sed -n 's/^+//p'; echo 'print(len(s3.list_buckets()["Buckets"]))'; } > $W/r.py; c "env -u AWS_ENDPOINT_URL python r.py" )
on; mkdir $W/n; cat > $W/n/package.json <<X
{"type":"module"}
X
(cd $W/n && npm i --silent @aws-sdk/client-s3 vitest); snip contrib/npm/README.md 16 > $W/n/a.mjs
{ echo 'import { S3Client, ListBucketsCommand } from "@aws-sdk/client-s3";'; snip README.md 110 | sed -n 's/^+//p'; echo 'console.log((await s3.send(new ListBucketsCommand({}))).Buckets.length)'; } > $W/n/b.mjs
off; curl -s -X POST localhost:4566/_cloudemu/reset; DIR=$W/n c 'node a.mjs; node b.mjs'
curl -s -X POST localhost:4566/_cloudemu/reset
cat > $W/ld.sh <<X
$(snip examples/local-dev/README.md 15)
X
on
sed -i 's/terraform init \&\& terraform apply/terraform init >\/dev\/null \&\& terraform apply -auto-approve/' $W/ld.sh; command -v terraform >/dev/null || sudo ln -sf "$(command -v tofu)" /usr/local/bin/terraform
N=25 T=300 DIR=$ROOT/examples/local-dev run examples/local-dev:15 $W/ld.sh
off; down
snip contrib/python/README.md 40 > $W/conftest.py; echo 'def test_x(): pass' > $W/test_x.py; c 'pytest -q .'
snip contrib/npm/README.md 34 > $W/n/package.json; echo 'import {test} from "vitest"; test("x",()=>{})' > $W/n/x.test.mjs; DIR=$W/n c 'npm test 2>&1 | grep -v "^$"'
cloudemu status | head -3
end
