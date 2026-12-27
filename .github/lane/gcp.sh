set +e +o pipefail; set -u
BASE=ee7d7eb25; W=/tmp/gate; mkdir -p $W/home $W/kube; REPO=$PWD
git rev-parse -q --verify $BASE^{commit} >/dev/null || git fetch -q origin development
git worktree add -q --detach $W/src-base $BASE
go build -o $W/head ./cmd/cloudemu || exit 1
(cd $W/src-base && go build -buildvcs=false -o $W/base ./cmd/cloudemu) || exit 1
cd $W
export HOME=$W/home AWS_CONFIG_FILE=$W/none AWS_SHARED_CREDENTIALS_FILE=$W/none AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_REGION=us-east-1 AWS_DEFAULT_REGION=us-east-1 AWS_PAGER= AWS_EC2_METADATA_DISABLED=true AWS_ENDPOINT_URL=http://127.0.0.1:4566
export AZURE_CONFIG_DIR=$W/az CLOUDSDK_CONFIG=$W/gcloud KUBECONFIG=$W/kube/config AZURE_CORE_COLLECT_TELEMETRY=false AZURE_CORE_NO_COLOR=1 AZURE_CORE_ONLY_SHOW_ERRORS=1
export HTTP_PROXY=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost
SUB=00000000-0000-0000-0000-000000000000; TEN=11111111-1111-1111-1111-111111111111
openssl req -x509 -newkey rsa:2048 -nodes -keyout key.pem -out cert.pem -days 30 -subj "/CN=cloudemu" -addext "subjectAltName=IP:127.0.0.1,DNS:localhost" -addext "basicConstraints=critical,CA:TRUE" 2>/dev/null
cat > hook.py <<'P'
import http.server,sys,os
class H(http.server.BaseHTTPRequestHandler):
  def do_POST(s):
    b=s.rfile.read(int(s.headers.get('content-length') or 0)).decode('utf8','replace')
    h={k.lower():v for k,v in s.headers.items() if k.lower().startswith(('x-','aeg','ce-','auth','content-type'))}
    open('/tmp/gate/hook.log','a').write(s.path+' '+str(sorted(h.items()))+' '+b.replace('\n',' ')+'\n')
    s.send_response(200);s.end_headers();s.wfile.write(b'{}')
  do_GET=do_PUT=do_OPTIONS=do_POST
  def log_message(*a):pass
http.server.ThreadingHTTPServer(('127.0.0.1',9099),H).serve_forever()
P
python3 hook.py & HP=$!
up() { # up <side>
  $W/$S serve --quiet --providers aws,azure,gcp,oci --gcp-grpc-port 4572 --tls-cert cert.pem --tls-key key.pem --persist --state-file $W/state-$S.json --persist-interval 2s >> $W/serve-$S.log 2>&1 & SP=$!
  for i in $(seq 60); do curl -sf -o /dev/null http://127.0.0.1:4566/_cloudemu/health && break; sleep 0.3; done; }
stopsrv() { kill $SP; wait $SP; echo "## stop rc=$?" ; }
crash() { sleep 7; kill -9 $SP; wait $SP 2>/dev/null; echo "## crashed"; }
norm() { sed -E 's/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/UUID/g; s/20[0-9]{2}-[0-9]{2}-[0-9]{2}[T ][0-9:.]+(Z|[+-][0-9:]+)?/TIME/g; s/\b(vpc|i|subnet|sg|ami|vol|eni|igw|rtb|r|acl|eipalloc|rtbassoc)-[0-9a-f]{8,17}/\1-ID/g; s/\b[0-9]{10}(\.[0-9]+)?\b/EPOCH/g; s/\b[0-9a-f]{32,}\b/HEX/g'; }
p() { # p <name> <cmd...>
  local n=$1; shift; local o rc; o=$(timeout 60 "$@" 2>&1 </dev/null); rc=$?; echo "## $n rc=$rc"; echo "$o" | head -c 2500 | norm; }
hooks() { sleep 2; echo "## hook $1"; [ -f hook.log ] && cut -c1-1500 hook.log | norm; rm -f hook.log; }
az_() { env REQUESTS_CA_BUNDLE=$W/cert.pem HTTPS_PROXY=http://127.0.0.1:4590 https_proxy=http://127.0.0.1:4590 az "$@"; }
azc() { curl -sk --cacert cert.pem --noproxy '*' -H 'Authorization: Bearer fake' -H 'Content-Type: application/json' "$@"; }
finish() { kill $HP 2>/dev/null
  for s in head; do echo "@@OUT $s"; cat out-$s.txt; done
  echo "@@DIFF base head"; diff -U2 out-base.txt out-head.txt | cut -c1-900
  for s in base head; do echo "@@SERVELOG $s"; tail -c 1500 serve-$s.log; done; exit 0; }
G=http://127.0.0.1:4569; P=demo-gate
export CLOUDSDK_CORE_PROJECT=$P CLOUDSDK_AUTH_ACCESS_TOKEN=fake CLOUDSDK_CORE_DISABLE_PROMPTS=1 CLOUDSDK_CORE_DISABLE_USAGE_REPORTING=true CLOUDSDK_COMPONENT_MANAGER_DISABLE_UPDATE_CHECK=true CLOUDSDK_COMPUTE_REGION=us-central1 CLOUDSDK_COMPUTE_ZONE=us-central1-a CLOUDSDK_CORE_CHECK_GCE_METADATA=false
for s in PUBSUB IAM SQL SECRETMANAGER CLOUDTASKS CLOUDSCHEDULER CLOUDKMS EVENTARC ARTIFACTREGISTRY LOGGING MONITORING SPANNER CONTAINER CLOUDRESOURCEMANAGER RUN CLOUDFUNCTIONS WORKFLOWS SERVICEUSAGE BIGTABLEADMIN FIRESTORE REDIS; do export CLOUDSDK_API_ENDPOINT_OVERRIDES_$s=$G/; done
export CLOUDSDK_API_ENDPOINT_OVERRIDES_STORAGE=$G/storage/v1/ CLOUDSDK_API_ENDPOINT_OVERRIDES_COMPUTE=$G/compute/v1/ CLOUDSDK_API_ENDPOINT_OVERRIDES_DNS=$G/dns/v1/
g="gcloud"; echo hello > o.txt; c() { curl -s -w ' [%{http_code}]' -H 'Authorization: Bearer fake' -H 'Content-Type: application/json' "$@"; }
[ -z "$($g config list --format='value(core.account)' 2>/dev/null)" ] || exit 1
setup() {
 p bkt $g storage buckets create gs://gate-bk --location=us-central1; p vers $g storage buckets update gs://gate-bk --versioning; for i in 1 2; do $g storage cp o.txt gs://gate-bk/keep >/dev/null 2>&1; done
 for t in t1 tsch tgcs; do p topic $g pubsub topics create $t; done; p pull $g pubsub subscriptions create s1 --topic=t1 --ack-deadline=10 --message-filter='attributes.color="red"'; p push $g pubsub subscriptions create sp --topic=t1 --push-endpoint=http://127.0.0.1:9099/push; p s2 $g pubsub subscriptions create ssch --topic=tsch; p s3 $g pubsub subscriptions create sgcs --topic=tgcs
 p notif c -X POST $G/storage/v1/b/gate-bk/notificationConfigs -d "{\"topic\":\"//pubsub.googleapis.com/projects/$P/topics/tgcs\",\"payload_format\":\"JSON_API_V1\",\"event_types\":[\"OBJECT_FINALIZE\",\"OBJECT_DELETE\"],\"object_name_prefix\":\"in/\"}"
 p sch $g scheduler jobs create http jh --location=us-central1 --schedule='* * * * *' --uri=http://127.0.0.1:9099/sched --http-method=POST --message-body=hi --headers=X-A=b; p schp $g scheduler jobs create pubsub jp --location=us-central1 --schedule='0 0 1 1 *' --topic=tsch --message-body=tick --attributes=k=v
 p q $g tasks queues create tq --location=us-central1 --max-attempts=3; p sa $g iam service-accounts create sa1 --display-name=x; p sec $g secrets create sec1 --data-file=o.txt; p secv $g secrets versions add sec1 --data-file=f2.txt
 p kr $g kms keyrings create kr --location=global; p kk $g kms keys create kk --keyring=kr --location=global --purpose=encryption; p enc $g kms encrypt --key=kk --keyring=kr --location=global --plaintext-file=o.txt --ciphertext-file=ct
 p net $g compute networks create n1 --subnet-mode=custom; p sub $g compute networks subnets create sn1 --network=n1 --range=10.0.0.0/24 --region=us-central1; p fw $g compute firewall-rules create fw1 --network=n1 --allow=tcp:22; p vm $g compute instances create vm1 --zone=us-central1-a --machine-type=e2-micro --subnet=sn1 --labels=a=b
 p sql $g sql instances create sq1 --database-version=POSTGRES_15 --tier=db-f1-micro --region=us-central1; p sqldb $g sql databases create d1 --instance=sq1; p dns $g dns managed-zones create z1 --dns-name=ex.com. --description=x; p rr $g dns record-sets create www.ex.com. --zone=z1 --type=A --ttl=60 --rrdatas=1.2.3.4
 p ar $g artifacts repositories create ar1 --repository-format=docker --location=us-central1; p sp $g spanner instances create sp1 --config=regional-us-central1 --description=x --nodes=1; p spdb $g spanner databases create d1 --instance=sp1 --ddl='CREATE TABLE T (id INT64) PRIMARY KEY(id)'; p log $g logging write l1 hello
 p run $g run deploy svc1 --image=gcr.io/x/y --region=us-central1 --allow-unauthenticated; p wf $g workflows deploy w1 --location=us-central1 --source=wf.yaml; p bt $g bigtable instances create bt1 --display-name=x --cluster-config=id=c1,zone=us-central1-a,nodes=1
 p fs c -X PATCH "$G/v1/projects/$P/databases/(default)/documents/c/d" -d '{"fields":{"a":{"integerValue":"7"},"t":{"timestampValue":"2026-01-01T00:00:00Z"}}}'
 p gke $g container clusters create gk1 --zone=us-central1-a --num-nodes=1; EP=$($g container clusters describe gk1 --zone=us-central1-a --format='value(endpoint)' 2>/dev/null); k="kubectl --kubeconfig /dev/null --insecure-skip-tls-verify --token=fake -s https://${EP#https://}"; p kcm $k create configmap c --from-literal=a=b
}
printf 'main:\n  steps:\n    - r:\n        return: 1\n' > wf.yaml; echo two > f2.txt
readall() {
 p obj $g storage ls -a gs://gate-bk/keep; p cat $g storage cat gs://gate-bk/keep; p bk $g storage buckets describe gs://gate-bk; p topics $g pubsub topics list; p sub $g pubsub subscriptions list; p notif c $G/storage/v1/b/gate-bk/notificationConfigs; p sch $g scheduler jobs describe jp --location=us-central1; p tq $g tasks queues describe tq --location=us-central1; p sa $g iam service-accounts list; p sec $g secrets versions access latest --secret=sec1; p secl $g secrets versions list sec1; p dec $g kms decrypt --key=kk --keyring=kr --location=global --ciphertext-file=ct --plaintext-file=-
 p vm $g compute instances describe vm1 --zone=us-central1-a; p fw $g compute firewall-rules describe fw1; p sn $g compute networks subnets describe sn1 --region=us-central1; p sql $g sql instances describe sq1; p sqldb $g sql databases list --instance=sq1; p rr $g dns record-sets list --zone=z1; p ar $g artifacts repositories describe ar1 --location=us-central1; p sp $g spanner instances describe sp1; p spddl $g spanner databases ddl describe d1 --instance=sp1; p log $g logging read 'logName:l1' --format='value(textPayload)'; p run $g run services describe svc1 --region=us-central1; p wf $g workflows describe w1 --location=us-central1; p bt $g bigtable instances list; p fs c "$G/v1/projects/$P/databases/(default)/documents/c/d"; p gke $g container clusters describe gk1 --zone=us-central1-a; p kcm $k get cm c -o 'jsonpath={.data}'; p ops $g compute operations list --format='value(operationType,status)'
}
deliver() {
 p pub $g pubsub topics publish t1 --message=red --attribute=color=red; p pub $g pubsub topics publish t1 --message=blue --attribute=color=blue; p pull $g pubsub subscriptions pull s1 --auto-ack --limit=5 --format='json(message.data,message.attributes)'
 p runp $g scheduler jobs run jp --location=us-central1; p runh $g scheduler jobs run jh --location=us-central1; p task $g tasks create-http-task --queue=tq --location=us-central1 --url=http://127.0.0.1:9099/task --method=POST --body-content=x --header=X-T:1
 $g storage cp o.txt gs://gate-bk/in/a >/dev/null 2>&1; $g storage cp o.txt gs://gate-bk/out >/dev/null 2>&1; sleep 1; for s in ssch sgcs; do p "pull $s" $g pubsub subscriptions pull $s --auto-ack --limit=9 --format='json(message.data,message.attributes)'; done
 p tasks $g tasks list --queue=tq --location=us-central1; hooks gcp; }
del() {
 p dnet $g compute networks delete n1; p dvm $g compute instances delete vm1 --zone=us-central1-a; p dvm2 $g compute instances describe vm1 --zone=us-central1-a; p dfw $g compute firewall-rules delete fw1; p dsn $g compute networks subnets delete sn1 --region=us-central1; p dnet2 $g compute networks delete n1; p gnet $g compute networks describe n1
 p dt $g pubsub topics delete t1; p gs $g pubsub subscriptions describe s1 --format='value(topic)'; p gt $g pubsub topics describe t1; p dsql $g sql instances delete sq1; p gsql $g sql instances describe sq1; p dz $g dns managed-zones delete z1; p drr $g dns record-sets delete www.ex.com. --zone=z1 --type=A; p dz2 $g dns managed-zones delete z1; p dsec $g secrets delete sec1; p gsec $g secrets describe sec1; p db $g storage buckets delete gs://gate-bk; p drm $g storage rm -r gs://gate-bk; p gb $g storage buckets describe gs://gate-bk; p dsp $g spanner instances delete sp1; p gsp $g spanner databases list --instance=sp1; p dar $g artifacts repositories delete ar1 --location=us-central1; p dgke $g container clusters delete gk1 --zone=us-central1-a; p dsch $g scheduler jobs delete jp --location=us-central1; p gsch $g scheduler jobs describe jp --location=us-central1; p drun $g run services delete svc1 --region=us-central1; p dbt $g bigtable instances delete bt1; }
for S in base head; do up; { setup; echo "@ live"; readall > ra; cat ra; deliver; stopsrv; up; echo "@ after stop"; readall > rb; diff ra rb; deliver; $g storage cp o.txt gs://gate-bk/late >/dev/null 2>&1; crash; up; echo "@ after kill"; readall > rc; diff ra rc; p late $g storage cat gs://gate-bk/late; deliver; echo "@ cron"; sleep 62; hooks cron | cut -c1-300; echo "@ delete"; del; } > out-$S.txt 2>&1; kill $SP; wait $SP; rm -f hook.log; done
finish
