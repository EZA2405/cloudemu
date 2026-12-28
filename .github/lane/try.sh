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
const n=process.argv[2], lib=process.argv[3], r=process.argv[4]==="true"; const bn="js-"+n+"-"+lib+"-"+r;
(async()=>{const s=new Storage(v[n]());
await s.createBucket(bn); await s.bucket(bn).file("a.txt").save("hi",{resumable:r});
const [d]=await s.bucket(bn).file("a.txt").download(); if(d.toString()!=="hi")throw new Error("got "+d); console.log("OK node "+bn)})().catch(e=>{console.log("NO node "+bn+" "+String(e.message).slice(0,200));process.exit(1)})
P
for r in false true; do for x in pass tok; do timeout 60 node g.js $x v9 $r || true; done; done
npm i --silent @google-cloud/storage@7.16.0 google-auth-library@9
for r in false true; do for x in pass tok; do timeout 60 node g.js $x v7 $r || true; done; done
