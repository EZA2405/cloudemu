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
printf 'def handler(e,c): return e\n' > index.py; python3 -c "import zipfile;zipfile.ZipFile('/tmp/gate/f.zip','w').write('/tmp/gate/index.py','index.py')"
A=000000000000; echo hello > o.txt
setup() {
 A=$(aws sts get-caller-identity --query Account --output text)
 aws iam create-role --role-name r1 --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}' >/dev/null
 for f in fn fn2; do p fn aws lambda create-function --function-name $f --runtime python3.12 --role arn:aws:iam::$A:role/r1 --handler index.handler --zip-file fileb://f.zip --query State; done
 for q in q-sns q-eb q-s3 q-dlq q-lam; do aws sqs create-queue --queue-name $q >/dev/null; done
 for i in s3 sns events lambda; do aws lambda add-permission --function-name fn --statement-id $i --action lambda:InvokeFunction --principal $i.amazonaws.com >/dev/null; done
 aws lambda update-function-event-invoke-config --function-name fn --destination-config "OnSuccess={Destination=arn:aws:sqs:us-east-1:$A:q-lam}" >/dev/null 2>&1 || p eic aws lambda put-function-event-invoke-config --function-name fn --destination-config "OnSuccess={Destination=arn:aws:sqs:us-east-1:$A:q-lam}"
 T=$(aws sns create-topic --name t1 --query TopicArn --output text)
 p sub aws sns subscribe --topic-arn $T --protocol sqs --notification-endpoint arn:aws:sqs:us-east-1:$A:q-sns --attributes '{"FilterPolicy":"{\"color\":[\"red\"]}"}' --return-subscription-arn --query 'starts_with(SubscriptionArn,`arn`)'
 p sublam aws sns subscribe --topic-arn $T --protocol lambda --notification-endpoint arn:aws:lambda:us-east-1:$A:function:fn --query 'starts_with(SubscriptionArn,`arn`)'
 p subhttp aws sns subscribe --topic-arn $T --protocol http --notification-endpoint http://127.0.0.1:9099/sns
 sleep 2; tk=$(grep -oE '"Token" ?: ?"[^"]+' hook.log | head -1 | sed 's/.*"//'); [ -n "$tk" ] && p confirm aws sns confirm-subscription --topic-arn $T --token $tk; hooks sns-confirm
 p rule aws events put-rule --name ru --event-pattern '{"source":["my.app"],"detail":{"n":[{"numeric":[">",5]}]}}'
 p tgt aws events put-targets --rule ru --targets "Id=1,Arn=arn:aws:sqs:us-east-1:$A:q-eb" "Id=2,Arn=arn:aws:lambda:us-east-1:$A:function:fn"
 aws s3 mb s3://gate-b >/dev/null
 p s3n aws s3api put-bucket-notification-configuration --bucket gate-b --notification-configuration "{\"QueueConfigurations\":[{\"Id\":\"q\",\"QueueArn\":\"arn:aws:sqs:us-east-1:$A:q-s3\",\"Events\":[\"s3:ObjectCreated:*\",\"s3:ObjectRemoved:*\"],\"Filter\":{\"Key\":{\"FilterRules\":[{\"Name\":\"prefix\",\"Value\":\"in/\"}]}}}],\"LambdaFunctionConfigurations\":[{\"Id\":\"l\",\"LambdaFunctionArn\":\"arn:aws:lambda:us-east-1:$A:function:fn\",\"Events\":[\"s3:ObjectCreated:Put\"]}]}"
 aws s3api put-bucket-versioning --bucket gate-b --versioning-configuration Status=Enabled
 aws s3 cp o.txt s3://gate-b/keep >/dev/null; aws s3 cp o.txt s3://gate-b/keep >/dev/null
 aws dynamodb create-table --table-name tb --attribute-definitions AttributeName=id,AttributeType=S --key-schema AttributeName=id,KeyType=HASH --billing-mode PAY_PER_REQUEST --stream-specification StreamEnabled=true,StreamViewType=NEW_IMAGE >/dev/null
 aws dynamodb put-item --table-name tb --item '{"id":{"S":"1"},"b":{"B":"aGk="},"n":{"N":"1.50"},"ss":{"SS":["a","b"]}}'
 K=$(aws kms create-key --query KeyMetadata.KeyId --output text); aws kms create-alias --alias-name alias/k --target-key-id $K; echo -n secret > pt; aws kms encrypt --key-id alias/k --plaintext fileb://pt --query CiphertextBlob --output text | base64 -d > ct
 aws secretsmanager create-secret --name sec --secret-string s3cret >/dev/null; aws secretsmanager put-secret-value --secret-id sec --secret-string new >/dev/null
 aws ssm put-parameter --name /p --value v --type SecureString >/dev/null; aws logs create-log-group --log-group-name lg; aws logs create-log-stream --log-group-name lg --log-stream-name s; aws logs put-log-events --log-group-name lg --log-stream-name s --log-events timestamp=$(date +%s000),message=hello >/dev/null
 V=$(aws ec2 create-vpc --cidr-block 10.9.0.0/16 --query Vpc.VpcId --output text); SN=$(aws ec2 create-subnet --vpc-id $V --cidr-block 10.9.1.0/24 --query Subnet.SubnetId --output text)
 I=$(aws ec2 run-instances --image-id ami-12345678 --instance-type t3.micro --subnet-id $SN --tag-specifications 'ResourceType=instance,Tags=[{Key=a,Value=b}]' --query 'Instances[0].InstanceId' --output text)
 aws rds create-db-instance --db-instance-identifier db --engine postgres --db-instance-class db.t3.micro --allocated-storage 20 --master-username u --master-user-password passw0rd1 >/dev/null
 SF=$(aws stepfunctions create-state-machine --name sm --role-arn arn:aws:iam::$A:role/r1 --definition '{"StartAt":"P","States":{"P":{"Type":"Wait","Seconds":2,"Next":"Q"},"Q":{"Type":"Pass","Result":{"x":1},"End":true}}}' --query stateMachineArn --output text)
 aws route53 create-hosted-zone --name ex.com --caller-reference 1 >/dev/null
 aws kinesis create-stream --stream-name ks --shard-count 1; aws kinesis put-record --stream-name ks --partition-key a --data aGk= >/dev/null
 aws ecr create-repository --repository-name app >/dev/null
 aws lambda create-event-source-mapping --function-name fn2 --event-source-arn arn:aws:sqs:us-east-1:$A:q-dlq --query State >/dev/null
 aws cloudwatch put-metric-alarm --alarm-name al --namespace N --metric-name M --statistic Average --period 60 --evaluation-periods 1 --threshold 5 --comparison-operator GreaterThanThreshold --alarm-actions $T
 aws eks create-cluster --name ek --role-arn arn:aws:iam::$A:role/r1 --resources-vpc-config subnetIds=$SN >/dev/null; aws eks update-kubeconfig --name ek --kubeconfig $W/kube/ek >/dev/null; k="kubectl --kubeconfig $W/kube/ek"
 p kns $k create ns n1; p kdep $k -n n1 create deployment web --image=nginx --replicas=2; p kcm $k -n n1 create configmap c --from-literal=a=b; p kexp $k -n n1 expose deployment web --port 80
}
readall() {
 p s3 aws s3api list-object-versions --bucket gate-b --prefix keep --query 'Versions[].[Key,Size,IsLatest,ETag]' --output text
 p s3body aws s3 cp s3://gate-b/keep -
 p s3nc aws s3api get-bucket-notification-configuration --bucket gate-b
 p ddb aws dynamodb get-item --table-name tb --key '{"id":{"S":"1"}}'
 p ddbs aws dynamodb describe-table --table-name tb --query 'Table.[TableStatus,StreamSpecification,BillingModeSummary.BillingMode]'
 p sns aws sns list-subscriptions --query 'Subscriptions[].[Protocol,Endpoint]' --output text
 p sqs aws sqs list-queues; p rule aws events describe-rule --name ru; p tgts aws events list-targets-by-rule --rule ru
 p role aws iam get-role --role-name r1; p kms aws kms decrypt --ciphertext-blob fileb://ct --query Plaintext
 p sec aws secretsmanager get-secret-value --secret-id sec --query '[SecretString,VersionStages]'; p secl aws secretsmanager list-secret-version-ids --secret-id sec --query 'length(Versions)'
 p ssm aws ssm get-parameter --name /p --with-decryption; p logs aws logs filter-log-events --log-group-name lg --query 'events[].message'
 p ec2 aws ec2 describe-instances --instance-ids $I --query 'Reservations[].Instances[].[State.Name,InstanceType,Tags,PrivateIpAddress==null,LaunchTime]'; p sn aws ec2 describe-subnets --subnet-ids $SN
 p rds aws rds describe-db-instances --query 'DBInstances[].[DBInstanceIdentifier,DBInstanceStatus,Endpoint,MasterUsername]'
 p sfn aws stepfunctions describe-state-machine --state-machine-arn $SF; p r53 aws route53 list-hosted-zones; p fn aws lambda get-function-configuration --function-name fn; p esm aws lambda list-event-source-mappings --function-name fn2
 p ks aws kinesis describe-stream-summary --stream-name ks
 it=$(aws kinesis get-shard-iterator --stream-name ks --shard-id shardId-000000000000 --shard-iterator-type TRIM_HORIZON --query ShardIterator --output text); p ksr aws kinesis get-records --shard-iterator "$it" --query 'Records[].Data'
 p ecr aws ecr describe-images --repository-name app --query 'imageDetails[].[imageTags,imageDigest]'
 p alarm aws cloudwatch describe-alarms --alarm-names al --query 'MetricAlarms[].[AlarmName,StateValue,AlarmActions]'
 p eks aws eks describe-cluster --name ek --query 'cluster.[status,version]'; p kget $k -n n1 get deploy,cm,svc,pods -o name; p kdp $k -n n1 get deploy web -o 'jsonpath={.status}'
}
drain() { p "recv $1" aws sqs receive-message --queue-url http://127.0.0.1:4566/$A/$1 --max-number-of-messages 10 --query 'Messages[].Body' --output text; aws sqs purge-queue --queue-url http://127.0.0.1:4566/$A/$1 2>/dev/null; }
deliver() {
 aws sns publish --topic-arn $T --message red --message-attributes '{"color":{"DataType":"String","StringValue":"red"}}' >/dev/null
 aws sns publish --topic-arn $T --message blue --message-attributes '{"color":{"DataType":"String","StringValue":"blue"}}' >/dev/null
 p put aws events put-events --entries '[{"Source":"my.app","DetailType":"d","Detail":"{\"n\":7}"},{"Source":"my.app","DetailType":"d","Detail":"{\"n\":3}"}]' --query FailedEntryCount
 aws s3 cp o.txt s3://gate-b/in/a >/dev/null; aws s3 cp o.txt s3://gate-b/out/a >/dev/null; aws s3 rm s3://gate-b/in/a >/dev/null
 aws sqs send-message --queue-url http://127.0.0.1:4566/$A/q-dlq --message-body x >/dev/null
 aws cloudwatch put-metric-data --namespace N --metric-name M --value ${1:-9}
 EX=$(aws stepfunctions start-execution --state-machine-arn $SF --query executionArn --output text)
 sleep 5; drain q-sns; drain q-eb; drain q-s3; drain q-lam; hooks sns
 p esmleft aws sqs get-queue-attributes --queue-url http://127.0.0.1:4566/$A/q-dlq --attribute-names ApproximateNumberOfMessages ApproximateNumberOfMessagesNotVisible
 p exec aws stepfunctions describe-execution --execution-arn $EX --query '[status,output]'
}
dock() { D="env -u HTTP_PROXY -u HTTPS_PROXY -u http_proxy -u https_proxy docker"
 aws ecr get-login-password | $D login -u AWS --password-stdin localhost:4566 >/dev/null 2>&1; echo "## login rc=$?"
 printf 'FROM scratch\nCOPY o.txt /o.txt\nCMD ["/o.txt"]\n' > Dockerfile; $D build -q -t localhost:4566/app:v1 . >/dev/null 2>&1; echo "## build rc=$?"
 p push $D push -q localhost:4566/app:v1; $D rmi localhost:4566/app:v1 >/dev/null; p pull $D pull -q localhost:4566/app:v1; p pushno $D push -q localhost:4566/nope:v1; p pullno $D pull -q localhost:4566/app:v2; }
pullagain() { $D rmi -f localhost:4566/app:v1 >/dev/null 2>&1; p repull $D pull -q localhost:4566/app:v1; }
del() {
 p dvpc aws ec2 delete-vpc --vpc-id $V; p dbkt aws s3api delete-bucket --bucket gate-b; p drepo aws ecr delete-repository --repository-name app; p drepof aws ecr delete-repository --repository-name app --force --query repository.repositoryName
 p drule aws events delete-rule --name ru; p rmt aws events remove-targets --rule ru --ids 1 2; p drule2 aws events delete-rule --name ru; p gr aws events describe-rule --name ru
 p dt aws dynamodb delete-table --table-name tb --query TableDescription.TableStatus; p gt aws dynamodb describe-table --table-name tb; p dtop aws sns delete-topic --topic-arn $T; p subs aws sns list-subscriptions-by-topic --topic-arn $T
 p dfn aws lambda delete-function --function-name fn; p gfn aws lambda get-function --function-name fn; p ddb aws rds delete-db-instance --db-instance-identifier db --skip-final-snapshot --query DBInstance.DBInstanceStatus; p gdb aws rds describe-db-instances --db-instance-identifier db
 p dsec aws secretsmanager delete-secret --secret-id sec; p gsec aws secretsmanager get-secret-value --secret-id sec; p rsec aws secretsmanager restore-secret --secret-id sec
 p dhz aws route53 delete-hosted-zone --id $(aws route53 list-hosted-zones --query 'HostedZones[0].Id' --output text) --query ChangeInfo.Status
 p kroll $k -n n1 set image deploy/web nginx=nginx:2; p kscale $k -n n1 scale deploy web --replicas=3; sleep 1; p kpods $k -n n1 get pods --no-headers -o 'custom-columns=S:.status.phase'; p kdel $k delete ns n1 --timeout=20s; p kg $k get ns n1; p deks aws eks delete-cluster --name ek --query cluster.status
}
for S in base head; do up; { setup; dock; echo "@ live"; readall > ra; cat ra; deliver; stopsrv; up; echo "@ after stop"; readall > rb; diff ra rb; deliver 10; pullagain
 aws sqs send-message --queue-url http://127.0.0.1:4566/$A/q-eb --message-body inflight >/dev/null; aws s3 cp o.txt s3://gate-b/late >/dev/null; crash; up; echo "@ after kill"; readall > rc; diff ra rc; p late aws s3 cp s3://gate-b/late -; drain q-eb; deliver 11; pullagain; echo "@ delete"; del; } > out-$S.txt 2>&1; kill $SP; wait $SP; rm -f hook.log kube/ek; done
finish
