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

q() { timeout 10 "$@" 2>&1 | grep -E '^cloudemu|^error|warn' | cut -c1-400; }
srv() { grep -E 'error|warn|saved|cloudemu: ' srv.log | cut -c1-330 | sort | uniq -c | head -6; }
fin() { kill $SP 2>/dev/null; wait $SP; echo "  [serve rc=$?]"; srv; }
echo "=== A shutdown with a busy client"
for X in base head; do C=$W/$X; for K in none longpoll upload slowread k8swatch sse; do rm -rf a.json a.json.d
bg $C serve --providers aws --persist --state-file ./a.json --persist-strategy on-shutdown --shutdown-timeout 4s
aws s3 mb s3://aaaa >/dev/null; aws sqs create-queue --queue-name q >/dev/null; CP=
case $K in longpoll) aws sqs receive-message --queue-url http://127.0.0.1:4566/000000000000/q --wait-time-seconds 20 >/dev/null 2>&1 & CP=$!;; upload) (printf 'PUT /aaaa/slow HTTP/1.1\r\nHost: 127.0.0.1:4566\r\nContent-Length: 100\r\n\r\nabc'; sleep 15) | nc 127.0.0.1 4566 >/dev/null 2>&1 & CP=$!;; slowread) (printf 'GET / HTTP/1.1\r\n'; sleep 15) | nc 127.0.0.1 4566 >/dev/null 2>&1 & CP=$!;; k8swatch) aws eks create-cluster --name kk --role-arn arn:aws:iam::000000000000:role/x --resources-vpc-config '{}' >/dev/null 2>&1; aws iam create-role --role-name x --assume-role-policy-document '{"Version":"2012-10-17","Statement":[]}' >/dev/null 2>&1; U=$(aws eks describe-cluster --name kk --query cluster.endpoint --output text); echo "$U"; curl -skN "$U/api/v1/pods?watch=true" >/dev/null 2>&1 & CP=$!;; sse) curl -sN -X POST http://127.0.0.1:4566/ -H 'X-Amz-Target: Logs_20140328.StartLiveTail' -H 'Content-Type: application/x-amz-json-1.1' -d '{"logGroupIdentifiers":["x"]}' >/dev/null 2>&1 & CP=$!;; esac
sleep 1.5; T=$(date +%s); kill $SP; wait $SP; echo "## $X $K rc=$? secs=$(( $(date +%s)-T )) state=$(ls a.json 2>/dev/null)"; srv; [ -n "$CP" ] && kill $CP 2>/dev/null
[ -f a.json ] && { bg $C serve --providers aws --persist --state-file ./a.json --persist-strategy manual; echo "after: $(buckets)"; kill $SP; wait $SP; }; done; done
echo "=== B old home"
$B start --persist >/dev/null; aws s3 mb s3://bold; p $B snapshot save one; p $B stop; p $H start --persist; p $H status; ls $HOME/.cloudemu; p $H start; p $H snapshot load one; aws s3 mb s3://bnew; p $H stop; p $H start --persist; p $H delete; ls -A $HOME/.cloudemu; rm -rf $HOME/.cloudemu
echo "=== C lifecycle head"
p $H start --persist; aws s3 mb s3://bone; aws s3 cp f s3://bone/k >/dev/null; echo body > f; aws s3 cp f s3://bone/k >/dev/null
CR=$(aws sts get-session-token --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
p $H snapshot save s1; aws s3 mb s3://btwo; p $H snapshot save s2; p $H snapshot load s1; echo "buckets: $(buckets)"; aws s3 cp s3://bone/k -; aws s3 mb s3://bthree; sleep 16; PID=$(pgrep -f 'head serve'); kill -9 $PID; sleep 1; p $H status; p $H doctor | tail -3; p $H start --persist; echo "buckets: $(buckets)"; aws s3 cp s3://bone/k -; p $H stop; p $H start; echo "no persist: $(buckets)"; p $H stop; p $H start --persist; echo "persist again: $(buckets)"
head -c 3000 $HOME/.cloudemu/snapshots/s1.json > $HOME/.cloudemu/snapshots/cut.json; sed 's/bone/bxxx/' $HOME/.cloudemu/snapshots/s1.json > $HOME/.cloudemu/snapshots/edit.json; echo '{}' > $HOME/.cloudemu/snapshots/empty.json; p $H snapshot list; for x in cut edit empty; do p $H snapshot load $x; done; echo "buckets: $(buckets)"; p $H snapshot save s1 --force; p $H stop; cp $HOME/.cloudemu/snapshots/s1.json ./b.json
q $H serve --persist --state-file ./b.json
q $H start --providers aws --aws-port 4566 --bogus; p $H start --bogus; p $H delete; ls -AR $HOME/.cloudemu | head
echo "=== D subset"
bg $H serve --persist --state-file ./m.json; aws s3 mb s3://mmmm; curl -s -X POST 'http://127.0.0.1:4569/storage/v1/b?project=cloudemu-local' -d '{"name":"gmmm"}' -o /dev/null -w '%{http_code}\n'; curl -s http://127.0.0.1:4566/_cloudemu/snapshot > full.json; fin
bg $H serve --providers aws --persist --state-file ./m.json; echo "$(buckets)"; aws s3 mb s3://mtwo; curl -s http://127.0.0.1:4566/_cloudemu/snapshot > sub.json; curl -s -X POST --data-binary @full.json http://127.0.0.1:4566/_cloudemu/snapshot; echo; fin
bg $H serve --persist --state-file ./m.json; echo "$(buckets)"; curl -s 'http://127.0.0.1:4569/storage/v1/b?project=cloudemu-local' | grep -o gmmm | head -1; curl -s -X POST --data-binary @sub.json http://127.0.0.1:4566/_cloudemu/snapshot; echo; echo "$(buckets)"; curl -s -X POST http://127.0.0.1:4566/_cloudemu/reset; fin; bg $H serve --persist --state-file ./m.json; echo "after reset: $(buckets)"; fin
echo "=== E full disk"
mkdir full; sudo mount -t tmpfs -o size=2m,mode=777 tmpfs full; dd if=/dev/urandom of=big bs=1M count=6 2>/dev/null
bg $H serve --providers aws --persist --state-file ./full/s.json --persist-interval 1s; aws s3 mb s3://ffff; sleep 3; health; aws s3 cp big s3://ffff/big >/dev/null; sleep 4; health; df full | tail -1; aws s3 mb s3://ftwo; aws s3 rm s3://ffff/big; sleep 4; health; df full|tail -1; aws s3 cp big s3://ffff/big >/dev/null; sleep 3; fin
bg $H serve --providers aws --persist --state-file ./full/s.json --persist-interval 1s; echo "buckets: $(buckets)"; fin; sudo umount full
echo "=== F file mount same fs"; echo -n > hostfile.json; echo -n > tgt.json; sudo mount --bind hostfile.json tgt.json; bg $H serve --providers aws --persist --state-file ./tgt.json --persist-interval 1s; aws s3 mb s3://tttt; sleep 3; health; fin; ls -la hostfile.json; sudo umount tgt.json
echo "=== G deleted/moved while running"
bg $H serve --providers aws --persist --state-file ./z.json --persist-interval 1s; aws s3 mb s3://zzzz; sleep 3; mv z.json zb.json; aws s3 mb s3://ztwo; sleep 3; health; mv zb.json z.json; sleep 3; health; rm -rf z.json z.json.d; aws s3 mb s3://zthree; sleep 3; health; fin
bg $H serve --providers aws --persist --state-file ./y.json --persist-interval 1s; aws s3 mb s3://yyyy; sleep 3; q $H serve --providers aws --aws-port 4999 --k8s-port '' --persist --state-file ./y.json; echo "follow the advice:"; rm -rf y.json y.json.d; q $H serve --providers aws --aws-port 4999 --k8s-port '' --persist --state-file ./y.json; aws s3 mb s3://ytwo; sleep 2; health; fin
echo "=== H sqs/iam state across kill -9 with interval"
bg $H serve --providers aws --persist --state-file ./h.json --persist-strategy on-request; aws s3 mb s3://hhhh; for i in $(seq 5); do aws sqs create-queue --queue-name q$i >/dev/null; done; sleep 2; kill -9 $SP; wait $SP 2>/dev/null; bg $H serve --providers aws --persist --state-file ./h.json; aws sqs list-queues --output text; echo "$(buckets)"; fin
exit 0
