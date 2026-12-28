# real aws CLI and boto3 against the new binary, and state from an older one
set +e
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_EC2_METADATA_DISABLED=true AWS_PAGER=
go build -o /tmp/new ./cmd/cloudemu || exit 1
git worktree add -q /tmp/oldtree origin/development && (cd /tmp/oldtree && go build -o /tmp/old ./cmd/cloudemu) || exit 1
python3 -m venv /tmp/v && /tmp/v/bin/pip -q install boto3 requests; /tmp/v/bin/pip list 2>/dev/null | grep boto
up() { b=$1; shift; "$b" serve --aws-port 4566 "$@" >/tmp/srv.log 2>&1 & P=$!; for i in $(seq 60); do curl -s -o /dev/null http://127.0.0.1:4566/_cloudemu/health && return; sleep 0.5; done; tail -5 /tmp/srv.log; }
down() { kill -TERM $P; wait $P 2>/dev/null; }
A="aws --endpoint-url http://127.0.0.1:4566"
cat > /tmp/post.py <<'PY'
import boto3, requests, sys
from botocore.config import Config
kid,sec=(sys.argv[1:3] if len(sys.argv)>2 else ("test","test"))
for name,cfg in (("default",None),("s3v4",Config(signature_version="s3v4"))):
    c=boto3.client("s3",endpoint_url="http://127.0.0.1:4566",region_name="us-east-1",aws_access_key_id=kid,aws_secret_access_key=sec,config=cfg)
    f=c.generate_presigned_post("posts","a/${filename}",ExpiresIn=300)
    r=requests.post(f["url"],data=f["fields"],files={"file":("x.txt",b"hi")})
    print("POST",name,sorted(f["fields"]),r.status_code,r.text[:300])
PY
echo "== old binary: post"; up /tmp/old
$A s3api create-bucket --bucket posts >/dev/null; /tmp/v/bin/python /tmp/post.py; down
echo "== new binary"; up /tmp/new
$A s3api create-bucket --bucket posts >/dev/null; /tmp/v/bin/python /tmp/post.py
echo "-- EU constraint"; $A s3api create-bucket --bucket legacy-eu --create-bucket-configuration LocationConstraint=EU 2>&1
$A s3api get-bucket-location --bucket legacy-eu 2>&1
echo "-- regions"; $A s3 mb s3://eub --region eu-west-1; $A s3 ls; echo hi > /tmp/f
$A s3 cp /tmp/f s3://eub/f 2>&1; $A s3 ls s3://eub 2>&1; $A s3api head-bucket --bucket eub 2>&1
echo "-- cross region copy"; $A s3 cp /tmp/f s3://posts/f; $A s3 cp s3://posts/f s3://eub/g --region eu-west-1 --source-region us-east-1 2>&1; $A s3 sync s3://posts s3://eub --region eu-west-1 --source-region us-east-1 2>&1
echo "-- bucket names"; for b in admin clusters detector invitation organization restapis services tags functions accounts v2 model queues; do $A s3api create-bucket --bucket $b >/dev/null 2>/tmp/e || { echo "$b create: $(cat /tmp/e)"; continue; }; for c in "s3api put-object --bucket $b --key k/z --body /tmp/f" "s3api get-object --bucket $b --key k/z /tmp/o" "s3api list-objects-v2 --bucket $b" "s3api head-object --bucket $b --key k/z" "s3api get-bucket-location --bucket $b" "s3api delete-object --bucket $b --key k/z" "s3 rb s3://$b"; do $A $c >/dev/null 2>/tmp/e || echo "$b FAIL $c: $(cat /tmp/e)"; done; done; echo names done
echo "-- presigned url"; U=$($A s3 presign s3://posts/f); curl -s -w ' %{http_code}\n' "$U"
down
echo "== state of the old binary in the new one"; rm -rf /tmp/st; mkdir /tmp/st
up /tmp/old --persist --state-file /tmp/st/s.json
$A s3api create-bucket --bucket moved --create-bucket-configuration LocationConstraint=eu-west-1 >/dev/null
$A s3 cp /tmp/f s3://moved/f; $A s3 mb s3://native --region eu-west-1
$A s3api create-bucket --bucket vt >/dev/null; $A s3api put-bucket-versioning --bucket vt --versioning-configuration Status=Enabled
VID=$($A s3api put-object --bucket vt --key k --body /tmp/f --tagging a=b --query VersionId --output text)
echo "old tags by version: $($A s3api get-object-tagging --bucket vt --key k --version-id $VID --query TagSet --output text)"
down
up /tmp/new --persist --state-file /tmp/st/s.json; $A s3 ls
echo "new tags by version: $($A s3api get-object-tagging --bucket vt --key k --version-id $VID --output json)"; echo "new tags: $($A s3api get-object-tagging --bucket vt --key k --query TagSet --output text)"
echo "location: $($A s3api get-bucket-location --bucket moved)"
for r in us-east-1 eu-west-1; do echo "ls moved from $r:"; timeout 30 $A s3 ls s3://moved --region $r 2>&1 | tail -3; timeout 30 $A s3api head-bucket --bucket moved --region $r 2>&1; done
$A s3 ls s3://native --region eu-west-1 && echo native ok
$A s3api create-bucket --bucket second --create-bucket-configuration LocationConstraint=eu-west-1; down
up /tmp/new --persist --state-file /tmp/st/s.json; $A s3 ls; $A s3api head-bucket --bucket second --region eu-west-1; curl -s -XPOST http://127.0.0.1:4566/_cloudemu/reset >/dev/null; echo "after reset: [$($A s3 ls)]"; $A s3 mb s3://second --region ap-south-1; down
echo "== enforce auth"; up /tmp/new --enforce-auth --admin-token adm; tail -3 /tmp/srv.log; down
true
