set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
/tmp/cloudemu serve > /tmp/s.log 2>&1 &
for i in $(seq 30); do curl -sf http://127.0.0.1:4566/_cloudemu/health && break; sleep 1; done
cd /tmp; python3 -m venv v; v/bin/pip -q install google-cloud-storage boto3
cat > g.py <<'P'
from google.cloud import storage
from google.auth.credentials import AnonymousCredentials
c=storage.Client(project="cloudemu-local", credentials=AnonymousCredentials(), client_options={"api_endpoint": "http://127.0.0.1:4569"})
b=c.create_bucket("py-demo"); b.blob("a.txt").upload_from_string("hi")
assert b.blob("a.txt").download_as_bytes()==b"hi"; print("python gcs ok",[x.name for x in c.list_buckets()])
P
timeout 60 v/bin/python g.py
cat > a.py <<'P'
import boto3
d=boto3.client("dynamodb")
d.create_table(TableName="demo",KeySchema=[{"AttributeName":"id","KeyType":"HASH"}],AttributeDefinitions=[{"AttributeName":"id","AttributeType":"S"}],BillingMode="PAY_PER_REQUEST")
d.transact_write_items(TransactItems=[{"Put":{"TableName":"demo","Item":{"id":{"S":"1"}}}}])
r=d.transact_get_items(TransactItems=[{"Get":{"TableName":"demo","Key":{"id":{"S":"1"}}}}]); assert r["Responses"][0]["Item"]; print("dynamodb transactions ok")
P
AWS_ENDPOINT_URL=http://127.0.0.1:4566 AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1 timeout 60 v/bin/python a.py
mkdir n; cd n; npm init -y >/dev/null; npm i --silent @google-cloud/storage
cat > g.js <<'P'
const {Storage}=require("@google-cloud/storage");
(async()=>{const s=new Storage({projectId:"cloudemu-local",apiEndpoint:"http://127.0.0.1:4569"});
await s.createBucket("js-demo"); await s.bucket("js-demo").file("a.txt").save("hi",{resumable:false});
const [d]=await s.bucket("js-demo").file("a.txt").download(); if(d.toString()!=="hi")throw 1; console.log("node gcs ok")})().catch(e=>{console.error(e);process.exit(1)})
P
timeout 60 node g.js
curl -s -o /dev/null -w '%{http_code} unknown aws op\n' -X POST http://127.0.0.1:4566/ -H 'X-Amz-Target: DynamoDB_20120810.NoSuchThing' -d '{}'
curl -s -w '\n%{http_code} unknown gcp path\n' http://127.0.0.1:4569/nosuch/v1/x
curl -sk -w '\n%{http_code} unknown azure\n' 'https://127.0.0.1:4568/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Nope/x?api-version=2024-01-01'
