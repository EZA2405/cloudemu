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
p() { local o rc; echo "\$ $*"; o=$(timeout 20 "$@" 2>&1 </dev/null); rc=$?; echo "$o" | head -c 900 | sed -E 's/20[0-9]{2}-[0-9-]+T[0-9:.]+(Z|[+-][0-9:]+)?/TIME/g'; echo "  [rc=$rc $SECONDS]"; }
c() { local m=$1 u=$2; shift 2; echo "> $m $u $*"; curl -s -m20 -w '\n  [%{http_code}]\n' -X $m -H 'Authorization: Bearer fake' -H 'Content-Type: application/json' "$G$u" ${1:+-d "$1"} | tr -s ' \n' ' ' | head -c 700; echo; }
g=gcloud
lists() { P=$1; for x in "compute instances list" "compute networks list" "compute networks create n1 --subnet-mode=custom" "storage buckets create gs://bk-$P" "storage buckets list" "pubsub topics create t" "pubsub topics list" "secrets create s --replication-policy=automatic" "iam service-accounts create sa1" "sql instances list" "container clusters list" "tasks queues list --location=us-central1" "scheduler jobs list --location=us-central1" "dns managed-zones list" "kms keyrings list --location=us-central1" "artifacts repositories list --location=us-central1" "logging sinks list" "spanner instances list" "redis instances list --region=us-central1" "workflows list --location=us-central1" "functions list" "services list --enabled --limit=3" "services enable run.googleapis.com" "projects describe $P" "projects get-iam-policy $P"; do p $g $x --project=$P; done
 c GET "/v1/projects/$P/databases/(default)/documents/a/b"; c POST "/v1/projects/$P/databases/(default)/documents:runQuery" '{"structuredQuery":{"from":[{"collectionId":"a"}]}}'; c GET "/bigquery/v2/projects/$P/datasets"; c GET "/v1/projects/$P/locations/us-central1/endpoints"; c GET "/v2/projects/$P/locations/us-central1/services"; c GET "/v3/projects/$P/alertPolicies"; c POST "/v2/entries:write" "{\"logName\":\"projects/$P/logs/x\",\"resource\":{\"type\":\"global\"},\"entries\":[{\"textPayload\":\"x\"}]}"; c POST /v2/entries:list "{\"resourceNames\":[\"projects/$P\"]}"; }
main() {
echo "=== undeclared"; lists ghost-proj-1
echo "=== new"; p $g projects create new-proj-1 --name=New; p $g projects create new-proj-1; p $g projects create BAD; p $g projects list; lists new-proj-1
NUM=$($g projects describe new-proj-1 --format='value(projectNumber)'); echo "num $NUM"; p $g compute networks list --project=$NUM; p $g secrets list --project=$NUM; p $g pubsub topics list --project=$NUM; p $g storage buckets list --project=$NUM
p $g services disable run.googleapis.com --project=new-proj-1; p $g services list --available --limit=3 --project=new-proj-1; p $g services enable nope.googleapis.com --project=new-proj-1; p $g services enable run.googleapis.com pubsub.googleapis.com --project=new-proj-1
echo "=== sts/vertex/state"
echo "=== deleted"; p $g projects delete new-proj-1; p $g projects delete new-proj-1; p $g projects create new-proj-1; p $g projects list; lists new-proj-1; p $g storage ls gs://bk-new-proj-1
c GET /storage/v1/b/bk-new-proj-1/o; c POST "/upload/storage/v1/b/bk-new-proj-1/o?uploadType=media&name=k" hi
echo "=== undeleted"; p $g projects undelete new-proj-1; p $g projects undelete new-proj-1; p $g projects undelete ghost-proj-1; lists new-proj-1; p $g projects delete ghost-proj-1
c POST "/upload/storage/v1/b/bk-new-proj-1/o?uploadType=media&name=k" hi
curl -s -X POST $G/_cloudemu/seed -d '{"gcpProjects":[{"id":"seed-proj-1"}]}'; curl -s -X POST $G/_cloudemu/seed -d '{"gcpProjects":["seed-proj-2"]}'; p $g pubsub topics list --project=seed-proj-1; p $g pubsub topics list --project=seed-proj-2
}
S=head; $W/$S serve --providers gcp --persist --state-file $W/$S.json > srv.log 2>&1 & SP=$!; for i in $(seq 60); do curl -s -o /dev/null $G/_cloudemu/health && break; sleep 0.3; done
main 2>&1; kill $SP; wait $SP
$W/head serve --providers gcp --persist --state-file $W/head.json > srv2.log 2>&1 & SP=$!; sleep 4; echo "=== after restart"; p $g projects list; p $g compute networks list --project=new-proj-1; p $g storage buckets list --project=new-proj-1; p $g compute networks list --project=ghost-proj-1; kill $SP; wait $SP
timeout 5 $W/head serve --providers gcp --gcp-project extra-1 --gcp-project BAD_ID; $W/head serve --providers gcp --gcp-project extra-1 >/dev/null & SP=$!; sleep 3; p $g compute networks list --project=extra-1; curl -s -X POST $G/_cloudemu/reset; p $g compute networks list --project=extra-1; kill $SP; wait $SP
exit 0
