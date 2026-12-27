set +e +o pipefail; set -u
BASE=ee7d7eb25; W=/tmp/gate; mkdir -p $W/home; 
git rev-parse -q --verify $BASE^{commit} >/dev/null || git fetch -q origin development
git worktree add -q --detach $W/src-base $BASE
go build -o $W/head ./cmd/cloudemu || exit 1
(cd $W/src-base && go build -buildvcs=false -o $W/base ./cmd/cloudemu) || exit 1
cd $W; mkdir w; cd w
export HOME=$W/home AWS_CONFIG_FILE=$W/none AWS_SHARED_CREDENTIALS_FILE=$W/none AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_PAGER= AWS_EC2_METADATA_DISABLED=true AWS_ENDPOINT_URL=http://127.0.0.1:4566 HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 NO_PROXY=127.0.0.1,localhost
H=$W/head; B=$W/base
p() { local o rc; echo "\$ $*"; o=$(timeout 90 "$@" 2>&1 </dev/null); rc=$?; echo "$o" | head -c 1800; echo "  [rc=$rc]"; }
health() { curl -s -m5 -w ' [%{http_code}]\n' http://127.0.0.1:4566/_cloudemu/health; }
bg() { "$@" > srv.log 2>&1 & SP=$!; for i in $(seq 40); do curl -s -m2 -o /dev/null http://127.0.0.1:4566/_cloudemu/health && break; kill -0 $SP 2>/dev/null || break; sleep 0.3; done; }
fin() { kill $SP 2>/dev/null; wait $SP; echo "  [serve rc=$?]"; tail -c 1500 srv.log; }
buckets() { aws s3api list-buckets --query 'Buckets[].Name' --output text; }

AZ=https://127.0.0.1:4568; SUB=00000000-0000-0000-0000-000000000000; G=http://127.0.0.1:4569
z() { local m=$1 u=$2; echo "> $m $u ${3:-}"; curl -sk -m20 -w ' [%{http_code}]\n' -X $m -H 'Authorization: Bearer fake' -H 'Content-Type: application/json' "$u" ${3:+-d "$3"} | tr -s ' \n' ' ' | head -c 600; echo; }
run() { X=$1; echo "@@@@ $X"; bg $W/$X serve --persist --state-file ./$X.json --persist-interval 1s
aws iam create-role --role-name rr --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":"*"},"Action":"sts:AssumeRole"}]}' >/dev/null
CR=$(aws sts assume-role --role-arn arn:aws:iam::000000000000:role/rr --role-session-name sess --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
OP=$(curl -s -X POST -H 'Content-Type: application/json' "$G/v1/projects/cloudemu-local/locations/us-central1/endpoints" -d '{"displayName":"e"}'); echo "$OP" | tr -s ' \n' ' ' | head -c 400; echo; ON=$(echo "$OP" | python3 -c 'import json,sys;print(json.load(sys.stdin)["name"])')
DS=$(curl -s -X POST -H 'Content-Type: application/json' "$G/v1/projects/cloudemu-local/locations/us-central1/datasets" -d '{"displayName":"d","metadataSchemaUri":"gs://x"}' | python3 -c 'import json,sys;print(json.load(sys.stdin)["name"])')
aws s3 mb s3://mets; aws s3api put-bucket-metrics-configuration --bucket mets --id all --metrics-configuration Id=all; for i in 1 2 3; do echo "$i" > f; aws s3 cp f s3://mets/k$i >/dev/null; aws s3 cp s3://mets/k$i - >/dev/null; done; aws s3 cp s3://mets/nope - >/dev/null 2>&1; sleep 62
Q="--namespace AWS/S3 --start-time $(date -u -d '-10 min' +%FT%TZ) --end-time $(date -u -d '+2 min' +%FT%TZ) --period 60 --statistics Sum"
for m in AllRequests GetRequests PutRequests HeadRequests 4xxErrors BytesUploaded; do echo "$m $(aws cloudwatch get-metric-statistics $Q --metric-name $m --dimensions Name=BucketName,Value=mets Name=FilterId,Value=all --query 'Datapoints[].Sum' --output text)"; done
for b in '{"name":"myhub1"}' '{"name":"a"}' '{"name":"bad_name!"}' '{}'; do z POST "$AZ/subscriptions/$SUB/providers/Microsoft.Devices/checkNameAvailability?api-version=2023-06-30" "$b"; done
z PUT "$AZ/subscriptions/$SUB/resourcegroups/rg1?api-version=2021-04-01" '{"location":"eastus"}'
z PUT "$AZ/subscriptions/$SUB/resourceGroups/rg1/providers/Microsoft.Devices/IotHubs/myhub1?api-version=2023-06-30" '{"location":"eastus","sku":{"name":"S1","capacity":1}}'
z POST "$AZ/subscriptions/$SUB/providers/Microsoft.Devices/checkNameAvailability?api-version=2023-06-30" '{"name":"MyHub1"}'
z PUT "$AZ/subscriptions/$SUB/resourceGroups/rg1/providers/Microsoft.Kusto/clusters/kust1?api-version=2023-08-15" '{"location":"eastus","sku":{"name":"Dev(No SLA)_Standard_E2a_v4","tier":"Basic","capacity":1}}'
for b in '{"name":"kust1","type":"Microsoft.Kusto/clusters"}' '{"name":"kust2","type":"Microsoft.Kusto/clusters"}' '{"name":"K!","type":"Microsoft.Kusto/clusters"}' '{"name":"abc"}' '{"name":"abc","type":"x"}'; do z POST "$AZ/subscriptions/$SUB/providers/Microsoft.Kusto/locations/eastus/checkNameAvailability?api-version=2023-08-15" "$b"; done
z POST "$AZ/subscriptions/$SUB/resourceGroups/rg1/providers/Microsoft.Kusto/clusters/kust1/checkNameAvailability?api-version=2023-08-15" '{"name":"db1","type":"Microsoft.Kusto/clusters/databases"}'
z POST "$AZ/subscriptions/$SUB/resourceGroups/rg1/providers/Microsoft.Kusto/clusters/nope/checkNameAvailability?api-version=2023-08-15" '{"name":"db1","type":"Microsoft.Kusto/clusters/databases"}'
sleep 2; kill -9 $SP; wait $SP 2>/dev/null; echo "--- after crash"; bg $W/$X serve --persist --state-file ./$X.json --enforce-auth --admin-token t
set -- $CR; AWS_ACCESS_KEY_ID=$1 AWS_SECRET_ACCESS_KEY=$2 AWS_SESSION_TOKEN=$3 aws sts get-caller-identity --output text; 
for o in $ON $DS; do curl -s -w ' [%{http_code}]\n' -H 'Authorization: Bearer t' $G/v1/$o | tr -s ' \n' ' ' | head -c 300; echo; done; curl -s -w ' [%{http_code}]\n' $G/v1/projects/cloudemu-local/locations/us-central1/endpoints | head -c 300
curl -s -X POST http://127.0.0.1:4566/_cloudemu/reset -H 'Authorization: Bearer t'; AWS_ACCESS_KEY_ID=$1 AWS_SECRET_ACCESS_KEY=$2 AWS_SESSION_TOKEN=$3 aws sts get-caller-identity --output text; curl -s -w ' [%{http_code}]\n' -H 'Authorization: Bearer t' $G/v1/$ON | head -c 300; fin; }
run head; run base; exit 0
