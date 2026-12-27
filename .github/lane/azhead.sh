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
base64 -d > lp.py <<'B64'
IiIibG9vcGJhY2stcHJveHkucHkgPGxpc3RlbiBwb3J0PiA8ZW11bGF0b3IgcG9ydD4KCkEgcHJveHkgb24gMTI3LjAuMC4xIHRoYXQgc2VuZHMgZXZlcnkgSFRUUFMgdHVubmVsIHRvIHRoZSBlbXVsYXRvciwgd2hhdGV2ZXIgaG9zdCB0aGUKY2xpZW50IGFza2VkIGZvci4gYXogdGhlbiBjYW5ub3QgcmVhY2ggcmVhbCBBenVyZSwgYW5kIGVhY2ggaG9zdCBpdCB3YW50ZWQgaXMgbG9nZ2VkLiIiIgppbXBvcnQgc29ja2V0LCBzeXMsIHRocmVhZGluZwoKVVAgPSAoIjEyNy4wLjAuMSIsIGludChzeXMuYXJndlsyXSkpCgpkZWYgcGlwZShhLCBiKToKICAgIHRyeToKICAgICAgICB3aGlsZSBkYXRhIDo9IGEucmVjdig2NTUzNik6CiAgICAgICAgICAgIGIuc2VuZGFsbChkYXRhKQogICAgZXhjZXB0IE9TRXJyb3I6CiAgICAgICAgcGFzcwogICAgZm9yIHMgaW4gKGEsIGIpOgogICAgICAgIHRyeToKICAgICAgICAgICAgcy5zaHV0ZG93bihzb2NrZXQuU0hVVF9SRFdSKQogICAgICAgIGV4Y2VwdCBPU0Vycm9yOgogICAgICAgICAgICBwYXNzCgpkZWYgaGFuZGxlKGMpOgogICAgYnVmID0gYiIiCiAgICB3aGlsZSBiIlxyXG5cclxuIiBub3QgaW4gYnVmOgogICAgICAgIGRhdGEgPSBjLnJlY3YoNDA5NikKICAgICAgICBpZiBub3QgZGF0YToKICAgICAgICAgICAgcmV0dXJuIGMuY2xvc2UoKQogICAgICAgIGJ1ZiArPSBkYXRhCiAgICBsaW5lID0gYnVmLnNwbGl0KGIiXHJcbiIpWzBdLmRlY29kZSgpCiAgICBpZiBub3QgbGluZS5zdGFydHN3aXRoKCJDT05ORUNUICIpOgogICAgICAgIGMuc2VuZGFsbChiIkhUVFAvMS4xIDQwNSBNZXRob2QgTm90IEFsbG93ZWRcclxuQ29udGVudC1MZW5ndGg6IDBcclxuXHJcbiIpCiAgICAgICAgcmV0dXJuIGMuY2xvc2UoKQogICAgcHJpbnQobGluZSwgZmlsZT1zeXMuc3RkZXJyLCBmbHVzaD1UcnVlKQogICAgdSA9IHNvY2tldC5jcmVhdGVfY29ubmVjdGlvbihVUCkKICAgIGMuc2VuZGFsbChiIkhUVFAvMS4xIDIwMCBDb25uZWN0aW9uIGVzdGFibGlzaGVkXHJcblxyXG4iKQogICAgdGhyZWFkaW5nLlRocmVhZCh0YXJnZXQ9cGlwZSwgYXJncz0oYywgdSksIGRhZW1vbj1UcnVlKS5zdGFydCgpCiAgICBwaXBlKHUsIGMpCgpzID0gc29ja2V0LnNvY2tldCgpCnMuc2V0c29ja29wdChzb2NrZXQuU09MX1NPQ0tFVCwgc29ja2V0LlNPX1JFVVNFQUREUiwgMSkKcy5iaW5kKCgiMTI3LjAuMC4xIiwgaW50KHN5cy5hcmd2WzFdKSkpCnMubGlzdGVuKDY0KQp3aGlsZSBUcnVlOgogICAgY29ubiwgXyA9IHMuYWNjZXB0KCkKICAgIHRocmVhZGluZy5UaHJlYWQodGFyZ2V0PWhhbmRsZSwgYXJncz0oY29ubiwpLCBkYWVtb249VHJ1ZSkuc3RhcnQoKQo=
B64
python3 -I lp.py 4590 4568 > proxy.log 2>&1 & PP=$!
R="https://127.0.0.1:4568/subscriptions/$SUB/resourceGroups/g1/providers"
login() { az_ config set core.instance_discovery=false extension.use_dynamic_install=no; az_ cloud register -n cloudemu --endpoint-resource-manager https://127.0.0.1:4568/; az_ cloud set -n cloudemu
 case "$(az_ cloud show --query endpoints.resourceManager -o tsv)" in https://127.0.0.1:4568*) ;; *) echo STOP; exit 1;; esac
 p login az_ login --service-principal -u 00000000-0000-0000-0000-000000000001 -p fake --tenant $TEN --query '[].state' ; }
export -f az_ 2>/dev/null; azz() { az_ "$@"; }
p() { local n=$1; shift; local o rc; o=$( (if [ "$1" = az_ ]; then shift; env REQUESTS_CA_BUNDLE=$W/cert.pem HTTPS_PROXY=http://127.0.0.1:4590 https_proxy=http://127.0.0.1:4590 timeout 45 az "$@"; else "$@"; fi) 2>&1 </dev/null); rc=$?; echo "## $n rc=$rc"; echo "$o" | head -c 2500 | norm; echo "$SECONDS $n" >> /tmp/gate/times; }
q='{n:name,s:provisioningState||properties.provisioningState,l:location,t:tags}'
sbput() { curl -sk --proxy http://127.0.0.1:4590 -H 'Authorization: Bearer fake' -o /dev/null -w '%{http_code}\n' "$@"; }
sbrecv() { for i in 1 2 3 4; do curl -sk --proxy http://127.0.0.1:4590 -H 'Authorization: Bearer fake' -X DELETE -w ' [%{http_code}]\n' "https://sbn1.servicebus.windows.net/t/subscriptions/$1/messages/head?timeout=1"; done; }
setup() {
 p group az_ group create -n g1 -l eastus --tags a=b
 p sa az_ storage account create -n sagate1 -g g1 -l eastus --sku Standard_LRS --query "$q"
 KEY=$(az_ storage account keys list -n sagate1 -g g1 --query '[0].value' -o tsv); st="--account-name sagate1 --account-key $KEY"
 p cont az_ storage container create -n c1 $st; echo hello > o.txt; p blob az_ storage blob upload -c c1 -n keep -f o.txt $st --query etag==null; p qc az_ storage queue create -n q1 $st; p tc az_ storage table create -n t1 $st; p ent az_ storage entity insert -t t1 --entity PartitionKey=a RowKey=b V=1 $st --query 'etag==null'
 p vnet az_ network vnet create -n v1 -g g1 --address-prefixes 10.1.0.0/16 --subnet-name s1 --subnet-prefixes 10.1.1.0/24 --query 'newVNet.[name,provisioningState,subnets[].name]'
 p nsg az_ network nsg create -n nsg1 -g g1 --query 'NewNSG.[name,length(defaultSecurityRules)]'; p nsgr az_ network nsg rule create -g g1 --nsg-name nsg1 -n r1 --priority 100 --destination-port-ranges 22 --query '[name,access,provisioningState]'
 p pip az_ network public-ip create -n ip1 -g g1 --sku Standard --query 'publicIp.[name,provisioningState,publicIPAllocationMethod]'
 p kv az_ keyvault create -n kvgate1 -g g1 -l eastus --query 'properties.[provisioningState,vaultUri]'; p kvs az_ keyvault secret set --vault-name kvgate1 -n s1 --value one --query '[name,value]'; p kvs2 az_ keyvault secret set --vault-name kvgate1 -n s1 --value two --query value; p kvk az_ keyvault key create --vault-name kvgate1 -n k1 --kty RSA --query key.kty
 p sbn az_ servicebus namespace create -n sbn1 -g g1 --sku Standard --query "$q"; p sbt az_ servicebus topic create -n t --namespace-name sbn1 -g g1 --query '[name,status]'
 for s in all sql corr; do p sub-$s az_ servicebus topic subscription create -n $s --topic-name t --namespace-name sbn1 -g g1 --query '[name,status,maxDeliveryCount]'; done
 for s in sql corr; do p ddef az_ servicebus topic subscription rule delete -n '$Default' --subscription-name $s --topic-name t --namespace-name sbn1 -g g1; done
 p rsql az_ servicebus topic subscription rule create -n r --subscription-name sql --topic-name t --namespace-name sbn1 -g g1 --filter-type SqlFilter --filter-sql-expression "color = 'red' AND n > 5" --query '[name,sqlFilter]'
 p rcor az_ servicebus topic subscription rule create -n r --subscription-name corr --topic-name t --namespace-name sbn1 -g g1 --filter-type CorrelationFilter --correlation-filter color=blue --query '[name,correlationFilter]'
 p egt az_ eventgrid topic create -n egt -g g1 -l eastus --query '[name,provisioningState]'
 p egs az_ eventgrid event-subscription create -n es --source-resource-id /subscriptions/$SUB/resourceGroups/g1/providers/Microsoft.EventGrid/topics/egt --endpoint http://127.0.0.1:9099/eg --subject-begins-with ok --query '[name,provisioningState]'
 p egs2 azc -X PUT "$R/Microsoft.EventGrid/topics/egt/eventSubscriptions/es2?api-version=2022-06-15" -d '{"properties":{"destination":{"endpointType":"WebHook","properties":{"endpointUrl":"http://127.0.0.1:9099/eg"}},"filter":{"subjectBeginsWith":"ok"}}}'
 SA=/subscriptions/$SUB/resourceGroups/g1/providers/Microsoft.Storage/storageAccounts/sagate1
 p sys az_ eventgrid system-topic create -n syst -g g1 -l eastus --topic-type Microsoft.Storage.StorageAccounts --source $SA --query '[name,provisioningState]'
 p syss azc -X PUT "$R/Microsoft.EventGrid/systemTopics/syst/eventSubscriptions/ss?api-version=2022-06-15" -d "{\"properties\":{\"destination\":{\"endpointType\":\"StorageQueue\",\"properties\":{\"resourceId\":\"$SA\",\"queueName\":\"q1\"}},\"filter\":{\"includedEventTypes\":[\"Microsoft.Storage.BlobCreated\",\"Microsoft.Storage.BlobDeleted\"]}}}"
 p syss2 azc -X PUT "$R/Microsoft.EventGrid/systemTopics/syst/eventSubscriptions/sh?api-version=2022-06-15" -d "{\"properties\":{\"destination\":{\"endpointType\":\"WebHook\",\"properties\":{\"endpointUrl\":\"http://127.0.0.1:9099/sys\"}}}}"
 p acr az_ acr create -n acrgate1 -g g1 --sku Basic --admin-enabled true --query '[name,provisioningState,loginServer]'; p dns az_ network dns zone create -n ex.com -g g1 --query '[name,numberOfRecordSets]'; p dnsr az_ network dns record-set a add-record -g g1 -z ex.com -n www -a 1.2.3.4 --query '[name,TTL,ttl]'
 p sql az_ sql server create -n sqlgate1 -g g1 -l eastus -u adm -p Passw0rd123 --query '[name,state]'; p sqldb az_ sql db create -n db1 -s sqlgate1 -g g1 --query '[name,status,sku.name]'
 p id az_ identity create -n id1 -g g1 --query '[name,clientId]'; p plan az_ appservice plan create -n pl1 -g g1 --sku B1 --is-linux --query "[name,provisioningState,sku.name]"; p redis az_ redis create -n redgate1 -g g1 -l eastus --sku Basic --vm-size c0 --query '[name,provisioningState]'
 p vm az_ vm create -n vm1 -g g1 --image Ubuntu2204 --vnet-name v1 --subnet s1 --admin-username u --admin-password Passw0rd12345 --public-ip-address '' --nsg '' --query '[powerState,privateIpAddress]'
 p aks az_ aks create -n aks1 -g g1 --node-count 1 --no-ssh-key --query '[provisioningState,powerState.code]'; az_ aks get-credentials -n aks1 -g g1 -f $W/kube/aks --overwrite-existing >/dev/null 2>&1; k="kubectl --kubeconfig $W/kube/aks"; p kcm $k create configmap c --from-literal=a=b
}
readall() {
 p glist az_ resource list -g g1 --query 'sort_by([].{n:name,t:type},&n)' -o tsv; p group az_ group show -n g1; p blob az_ storage blob download -c c1 -n keep $st --no-progress; p blobs az_ storage blob show -c c1 -n keep $st --query '[properties.contentLength,properties.etag,properties.contentSettings.contentMd5]'; p keys az_ storage account keys list -n sagate1 -g g1 --query '[].value'
 p ent az_ storage entity show -t t1 --partition-key a --row-key b $st --query V; p vnet az_ network vnet show -n v1 -g g1; p nsg az_ network nsg show -n nsg1 -g g1 --query 'securityRules'; p kvs az_ keyvault secret show --vault-name kvgate1 -n s1 --query '[id,value]'; p kvv az_ keyvault secret list-versions --vault-name kvgate1 -n s1 --query 'length(@)'; p kvk az_ keyvault key show --vault-name kvgate1 -n k1 --query 'key.[kid,n]'
 p sbk az_ servicebus namespace authorization-rule keys list -n RootManageSharedAccessKey --namespace-name sbn1 -g g1; p sbr az_ servicebus topic subscription rule list --subscription-name sql --topic-name t --namespace-name sbn1 -g g1; p eg az_ eventgrid topic key list -n egt -g g1; p sys azc "$R/Microsoft.EventGrid/systemTopics/syst/eventSubscriptions?api-version=2022-06-15"
 p acr az_ acr show -n acrgate1; p acrc az_ acr credential show -n acrgate1; p dnsr az_ network dns record-set list -g g1 -z ex.com; p sqldb az_ sql db show -n db1 -s sqlgate1 -g g1; p id az_ identity show -n id1 -g g1; p vm az_ vm get-instance-view -n vm1 -g g1 --query '[vmId,instanceView.statuses[].code,timeCreated]'; p aks az_ aks show -n aks1 -g g1 --query '[fqdn,provisioningState,kubernetesVersion]'; p kcm $k get cm c -o 'jsonpath={.data}'; p redis az_ redis list-keys -n redgate1 -g g1; p plan az_ appservice plan show -n pl1 -g g1 --query '[id,sku]'
}
deliver() {
 U=https://sbn1.servicebus.windows.net/t/messages
 for m in "red 7" "red 3" "blue 9"; do set -- $m; echo "## send $m $(sbput -X POST $U -H "color: \"$1\"" -H "n: $2" -H 'BrokerProperties: {"Label":"L"}' -d "$1-$2")"; done
 for s in all sql corr; do echo "## recv $s"; sbrecv $s; done
 EK=$(az_ eventgrid topic key list -n egt -g g1 --query key1 -o tsv)
 echo "## egpub $(curl -sk --proxy http://127.0.0.1:4590 -o /dev/null -w '%{http_code}' https://egt.eastus-1.eventgrid.azure.net/api/events?api-version=2018-01-01 -H "aeg-sas-key: $EK" -H 'content-type: application/json' -d '[{"id":"1","subject":"ok/a","eventType":"T","eventTime":"2026-01-01T00:00:00Z","dataVersion":"1","data":{"a":1}},{"id":"2","subject":"no","eventType":"T","eventTime":"2026-01-01T00:00:00Z","dataVersion":"1","data":{}}]')"
 az_ storage blob upload -c c1 -n in/a -f o.txt $st --overwrite >/dev/null 2>&1; az_ storage blob delete -c c1 -n in/a $st >/dev/null; hooks eg
 p q1 az_ storage message get --queue-name q1 --num-messages 10 $st --query '[].content'; az_ storage message clear --queue-name q1 $st >/dev/null
}
del() {
 p dvnet az_ network vnet delete -n v1 -g g1; p dvm az_ vm delete -n vm1 -g g1 --yes; p svm az_ vm show -n vm1 -g g1; p dnsg az_ network nsg delete -n nsg1 -g g1; p snsg az_ network nsg show -n nsg1 -g g1; p ddb az_ sql db delete -n db1 -s sqlgate1 -g g1 --yes; p sdb az_ sql db show -n db1 -s sqlgate1 -g g1; p dsb az_ servicebus topic delete -n t --namespace-name sbn1 -g g1; p ssb az_ servicebus topic subscription list --topic-name t --namespace-name sbn1 -g g1
 p dkv az_ keyvault delete -n kvgate1 -g g1; p skv az_ keyvault show -n kvgate1 -g g1; p ldel az_ keyvault list-deleted --query '[].name'; p rkv az_ keyvault recover -n kvgate1 --query name; p kvs az_ keyvault secret show --vault-name kvgate1 -n s1 --query value; p dacr az_ acr delete -n acrgate1 -g g1 --yes; p sacr az_ acr show -n acrgate1 -g g1; p dst az_ storage account delete -n sagate1 -g g1 --yes; p sst az_ storage account show -n sagate1 -g g1
 p dg az_ group delete -n g1 --yes; p sg az_ group show -n g1; p left az_ resource list --query '[].name'
}
for S in head; do up; rm -rf $W/az; { login; setup; hooks validate; echo "@ live"; readall > ra; cat ra; deliver; stopsrv; up; echo "@ after stop"; readall > rb; diff ra rb; deliver; az_ storage blob upload -c c1 -n late -f o.txt $st >/dev/null 2>&1; crash; up; echo "@ after kill"; readall > rc; diff ra rc; p late az_ storage blob download -c c1 -n late $st --no-progress; echo "@ delete"; del; } 2>&1; done
echo "@@TIMES"; awk '{d=$1-l; l=$1; if (d>15) print d,$2}' times; echo "@@HOSTS"; sort proxy.log | uniq -c | head -40; tail -c 1500 serve-head.log; kill $PP $HP; pkill -f "serve --quiet"; exit 0
