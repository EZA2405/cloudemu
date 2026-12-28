set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
/tmp/cloudemu serve > /tmp/s.log 2>&1 &
for i in $(seq 30); do curl -sf http://127.0.0.1:4566/_cloudemu/health && break; sleep 1; done
cd /tmp; mkdir n; cd n; npm init -y >/dev/null; npm i --silent @google-cloud/storage
npm ls @google-cloud/storage google-auth-library
cat > g.js <<'P'
const {Storage}=require("@google-cloud/storage"); const {PassThroughClient,OAuth2Client}=require("google-auth-library");
const base={projectId:"cloudemu-local",apiEndpoint:"http://127.0.0.1:4569"};
const v={pass:()=>({...base,authClient:new PassThroughClient()}),env:()=>{process.env.STORAGE_EMULATOR_HOST="http://127.0.0.1:4569";return {projectId:"cloudemu-local"}},tok:()=>{const c=new OAuth2Client();c.setCredentials({access_token:"test"});return {...base,authClient:c}}};
const n=process.argv[2];
(async()=>{const s=new Storage(v[n]());
await s.createBucket("js-"+n); await s.bucket("js-"+n).file("a.txt").save("hi");
const [d]=await s.bucket("js-"+n).file("a.txt").download(); if(d.toString()!=="hi")throw new Error("got "+d); console.log("OK node "+n)})().catch(e=>{console.log("NO node "+n+" "+String(e.message).slice(0,200));process.exit(1)})
P
for x in pass env tok; do timeout 60 node g.js $x || true; done
npm i --silent @google-cloud/storage@7.16.0 google-auth-library@9 && for x in pass env tok; do timeout 60 node g.js $x | sed 's/^/v7 /' || true; done
curl -s -o /dev/null -w '%{http_code} unknown aws op\n' -X POST http://127.0.0.1:4566/ -H 'X-Amz-Target: DynamoDB_20120810.NoSuchThing' -d '{}'
curl -s -w '\n%{http_code} unknown gcp path\n' http://127.0.0.1:4569/nosuch/v1/x
curl -sk -w '\n%{http_code} unknown azure\n' 'https://127.0.0.1:4568/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Nope/x?api-version=2024-01-01'
