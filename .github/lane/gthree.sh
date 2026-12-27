set +e +o pipefail; set -u
BASE=ee7d7eb25; W=/tmp/gate; mkdir -p $W/home; REPO=$PWD
git rev-parse -q --verify $BASE^{commit} >/dev/null || git fetch -q origin development
git worktree add -q --detach $W/src-base $BASE
go build -o $W/head ./cmd/cloudemu || exit 1
(cd $W/src-base && go build -buildvcs=false -o $W/base ./cmd/cloudemu) || exit 1
cd $W
export HOME=$W/home CLOUDSDK_CONFIG=$W/gcloud HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost
G=http://127.0.0.1:4569
export CLOUDSDK_AUTH_ACCESS_TOKEN=fake CLOUDSDK_CORE_DISABLE_PROMPTS=1 CLOUDSDK_CORE_DISABLE_USAGE_REPORTING=true CLOUDSDK_COMPONENT_MANAGER_DISABLE_UPDATE_CHECK=true CLOUDSDK_COMPUTE_REGION=us-central1 CLOUDSDK_COMPUTE_ZONE=us-central1-a CLOUDSDK_CORE_CHECK_GCE_METADATA=false CLOUDSDK_CORE_PROJECT=cloudemu-local
for s in PUBSUB IAM SQL SECRETMANAGER CLOUDTASKS CLOUDSCHEDULER CLOUDKMS EVENTARC ARTIFACTREGISTRY LOGGING MONITORING SPANNER CONTAINER CLOUDRESOURCEMANAGER RUN CLOUDFUNCTIONS WORKFLOWS SERVICEUSAGE BIGTABLEADMIN FIRESTORE REDIS; do export CLOUDSDK_API_ENDPOINT_OVERRIDES_$s=$G/; done
export CLOUDSDK_API_ENDPOINT_OVERRIDES_STORAGE=$G/storage/v1/ CLOUDSDK_API_ENDPOINT_OVERRIDES_COMPUTE=$G/compute/v1/ CLOUDSDK_API_ENDPOINT_OVERRIDES_DNS=$G/dns/v1/
gcloud version 2>/dev/null | head -1; [ -z "$(gcloud config list --format='value(core.account)' 2>/dev/null)" ] || exit 1
p() { local o rc; echo "\$ $*"; o=$(timeout 200 "$@" 2>&1 </dev/null); rc=$?; echo "$o" | head -c 900 | sed -E 's/20[0-9]{2}-[0-9-]+T[0-9:.]+(Z|[+-][0-9:]+)?/TIME/g'; echo "  [rc=$rc $SECONDS]"; }
c() { local m=$1 u=$2; shift 2; echo "> $m $u $*"; curl -s -m20 -w '\n  [%{http_code}]\n' -X $m -H 'Authorization: Bearer fake' -H 'Content-Type: application/json' "$G$u" ${1:+-d "$1"} | tr -s ' \n' ' ' | head -c 700; echo; }
g=gcloud
lists() { P=$1; for x in "compute instances list" "compute networks list" "compute networks create n1 --subnet-mode=custom" "storage buckets create gs://bk-$P" "storage buckets list" "pubsub topics create t" "pubsub topics list" "secrets create s --replication-policy=automatic" "iam service-accounts create sa1" "sql instances list" "container clusters list" "tasks queues list --location=us-central1" "scheduler jobs list --location=us-central1" "dns managed-zones list" "kms keyrings list --location=us-central1" "artifacts repositories list --location=us-central1" "logging sinks list" "spanner instances list" "redis instances list --region=us-central1" "workflows list --location=us-central1" "functions list" "services list --enabled --limit=3" "services enable run.googleapis.com" "projects describe $P" "projects get-iam-policy $P"; do p $g $x --project=$P; done
 c GET "/v1/projects/$P/databases/(default)/documents/a/b"; c POST "/v1/projects/$P/databases/(default)/documents:runQuery" '{"structuredQuery":{"from":[{"collectionId":"a"}]}}'; c GET "/bigquery/v2/projects/$P/datasets"; c GET "/v1/projects/$P/locations/us-central1/endpoints"; c GET "/v2/projects/$P/locations/us-central1/services"; c GET "/v3/projects/$P/alertPolicies"; c POST "/v2/entries:write" "{\"logName\":\"projects/$P/logs/x\",\"resource\":{\"type\":\"global\"},\"entries\":[{\"textPayload\":\"x\"}]}"; c POST /v2/entries:list "{\"resourceNames\":[\"projects/$P\"]}"; }
main() { export CLOUDSDK_CORE_PROJECT=cloudemu-local
p $g compute networks create nn1 --subnet-mode=custom; p $g compute instances create vma vmb --network=nn1; p $g compute instances create vmc --network=nn1; c GET /compute/v1/projects/cloudemu-local/zones/us-central1-a/instances/vmc
p $g compute instances create i1; p $g compute instances create i2; p $g compute instances delete i1 i2; p $g compute instances list
p $g compute firewall-rules create ff1 --network=nn1 --allow=tcp:99999 --source-ranges=10.0.0.0/33; c GET /compute/v1/projects/cloudemu-local/global/firewalls/ff1
p $g compute firewall-rules create ff2 --network=nn1 --allow=tcp:1; p $g compute firewall-rules delete ff1 ff2
printf -- '--b\r\nContent-Type: application/http\r\n\r\nGET /compute/v1/projects/cloudemu-local/zones/us-central1-a/instances HTTP/1.1\r\n\r\n--b--\r\n' | curl -s -w ' [%{http_code}]\n' -X POST $G/batch/compute/v1 -H 'Content-Type: multipart/mixed; boundary=b' --data-binary @-
p $g secrets create sec1 --replication-policy=automatic; N=$($g projects describe cloudemu-local --format='value(projectNumber)'); p $g secrets describe sec1 --project=$N; p $g secrets describe sec1; p $g compute networks list --project=$N --format='value(name)'; c GET /storage/v1/b/nope/o
p $g projects create my-new-proj; $g storage buckets create gs://bk-mnp-1 --project=my-new-proj; c GET /storage/v1/b/bk-mnp-1; $g projects describe my-new-proj
c POST /v2/entries:write '{"logName":"projects/typo-proj-9/logs/x","resource":{"type":"global"},"entries":[{"textPayload":"x"}]}'; p $g logging write x hello --project=typo-proj-9; p $g logging read textPayload:hello --project=typo-proj-9
}
for SD in head base; do echo "@@@@ $SD"; S=$SD; rm -f reqlog; $W/$S serve --providers gcp --log-requests > srv.log 2>&1 & SP=$!; for i in $(seq 60); do curl -s -o /dev/null $G/_cloudemu/health && break; sleep 0.3; done
main 2>&1; kill $SP; wait $SP; grep -i 'batch' srv.log | head -5; done; exit 0
