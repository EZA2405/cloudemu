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
echo "=== 1 lifecycle"
for X in base head; do C=$W/$X; echo "##### $X"
p $C version; p $C status; p $C stop; p $C snapshot save a; p $C snapshot list; p $C env; p $C doctor
p $C start --persist; p $C start --persist; p $C status; p $C doctor; p $C env
aws s3 mb s3://b1 ; echo body > f; aws s3 cp f s3://b1/k >/dev/null
aws iam create-role --role-name r --assume-role-policy-document '{}' >/dev/null 2>&1
CR=$(aws sts get-session-token --query 'Credentials.[AccessKeyId,SecretAccessKey,SessionToken]' --output text)
p $C snapshot save one; p $C snapshot save one; p $C snapshot save 'bad/name'; p $C snapshot save; p $C snapshot
aws s3 mb s3://b2; p $C snapshot save two; p $C snapshot list; p $C snapshot load nope; p $C snapshot load one; echo "buckets: $(buckets)"; aws s3 cp s3://b1/k - 
p $C snapshot delete two; p $C snapshot delete two; p $C snapshot list
p $C stop; p $C stop; ls -la $HOME/.cloudemu
p $C start --persist; echo "buckets: $(buckets)"; aws s3 cp s3://b1/k -
set -- $CR; AWS_ACCESS_KEY_ID=$1 AWS_SECRET_ACCESS_KEY=$2 AWS_SESSION_TOKEN=$3 aws sts get-caller-identity --output text
p $C start --bogus; p $C logs; 
kill -9 $(cat $HOME/.cloudemu/*pid* 2>/dev/null | grep -oE '[0-9]+' | head -1) ; sleep 1; p $C status; p $C doctor; p $C start --persist; echo "buckets: $(buckets)"; p $C stop
[ $X = base ] && cp -r $HOME/.cloudemu $W/old-home || true
p $C delete; p $C status; ls -A $HOME/.cloudemu 2>&1
done
echo "=== 2 upgrade: start/snapshot load on a base home"
cp -r $W/old-home $HOME/.cloudemu; find $HOME/.cloudemu -type f | head
p $H snapshot list; p $H start --persist; p $H status; p $H start; p $H snapshot load one; p $H snapshot list; p $H snapshot delete one; p $H stop; p $H delete; rm -rf $HOME/.cloudemu
echo "=== 3 base state file with head, then head state with base"
bg $B serve --providers aws --persist --state-file ./old.json; aws s3 mb s3://old; fin; ls -la; cp old.json old.bak
p timeout 10 $H serve --persist --state-file ./old.json; cmp old.json old.bak && echo unchanged; ls -d old.json*
bg $H serve --persist --state-file ./new.json; aws s3 mb s3://new; aws s3 cp f s3://new/k; fin; ls -la new.json new.json.d; cat new.json | head -c 600
p timeout 10 $B serve --persist --state-file ./new.json; ls -la new.json
echo "=== 4 two servers"
bg $H serve --providers aws --persist --state-file ./new.json; health
p timeout 10 $H serve --providers aws --aws-port 4999 --persist --state-file ./new.json
ln -s new.json lnk.json; p timeout 10 $H serve --providers aws --aws-port 4999 --persist --state-file ./lnk.json
p timeout 10 $H serve --providers aws
fin; ls -A new.json.d
echo "=== 5 corrupt, missing, empty, dir, deleted while running"
cp -r new.json c.json; cp -r new.json.d c.json.d; head -c 50 new.json > c.json; p timeout 10 $H serve --providers aws --persist --state-file ./c.json
rm c.json; p timeout 10 $H serve --providers aws --persist --state-file ./c.json
cp new.json c.json; F=$(find c.json.d/segments -name 's3*' | head -1); echo x >> $F; p timeout 10 $H serve --providers aws --persist --state-file ./c.json
mkdir d.json; p timeout 10 $H serve --providers aws --persist --state-file ./d.json
p timeout 10 $H serve --providers aws --persist --state-file ./no/such/s.json
p timeout 10 $H serve --providers aws --persist
bg $H serve --providers aws --persist --state-file ./z.json --persist-interval 1s; aws s3 mb s3://z; sleep 3; rm z.json; aws s3 mb s3://z2; sleep 3; health; p $H doctor; fin
echo "=== 6 read-only dir"
mkdir ro; bg $H serve --providers aws --persist --state-file ./ro/s.json --persist-interval 1s; aws s3 mb s3://r1; sleep 3; health; chmod -R a-w ro; aws s3 mb s3://r2; sleep 3; health; chmod -R u+w ro; sleep 3; health; fin
chmod -R a-w ro; p timeout 10 $H serve --providers aws --persist --state-file ./ro/s.json; chmod -R u+w ro; mkdir ro2; chmod a-w ro2; p timeout 10 $H serve --providers aws --persist --state-file ./ro2/s.json
echo "=== 7 full disk"
mkdir full; sudo mount -t tmpfs -o size=2m,mode=777 tmpfs full; dd if=/dev/urandom of=big bs=1M count=6 2>/dev/null
bg $H serve --providers aws --persist --state-file ./full/s.json --persist-interval 1s; aws s3 mb s3://f1; sleep 3; health; aws s3 cp big s3://f1/big >/dev/null; sleep 4; health; df full | tail -1; aws s3 rm s3://f1/big; sleep 4; health; df full|tail -1; aws s3 cp big s3://f1/big >/dev/null; sleep 3; fin; find full | head
p timeout 10 $H serve --providers aws --persist --state-file ./full/s.json
bg $H serve --providers aws --persist --state-file ./full/s.json --persist-interval 1s; echo "buckets: $(buckets)"; fin; sudo umount full
p $H serve --persist --state-file x.json --persist-strategy foo; p $H serve --persist --state-file x.json --persist-interval 0
echo "=== 8 file mount"
echo -n > hostfile.json; echo -n > tgt.json; sudo mount --bind hostfile.json tgt.json; p timeout 10 $H serve --providers aws --persist --state-file ./tgt.json; sudo umount tgt.json
echo "=== 9 providers subset"
bg $H serve --persist --state-file ./m.json; aws s3 mb s3://m; curl -s -X POST 'http://127.0.0.1:4569/storage/v1/b?project=cloudemu-local' -d '{"name":"gm"}' -o /dev/null -w '%{http_code}\n'; fin
bg $H serve --providers aws --persist --state-file ./m.json; echo "buckets: $(buckets)"; aws s3 mb s3://m2; p $H snapshot save sub; fin
bg $H serve --persist --state-file ./m.json; echo "buckets: $(buckets)"; curl -s 'http://127.0.0.1:4569/storage/v1/b?project=cloudemu-local' | head -c 300; p $H snapshot save full; fin
bg $H serve --providers aws; p $H snapshot load full; p $H snapshot load sub; echo "buckets: $(buckets)"; curl -s -X POST --data-binary @old.bak http://127.0.0.1:4566/_cloudemu/snapshot; head -c 300 $HOME/.cloudemu/snapshots/sub.json > $HOME/.cloudemu/snapshots/cut.json; p $H snapshot list; p $H snapshot load cut; fin
echo "=== 10 skipped saves"
bg $H serve --providers aws --persist --state-file ./s.json --persist-interval 1s
aws sqs create-queue --queue-name q >/dev/null; aws sqs receive-message --queue-url http://127.0.0.1:4566/000000000000/q --wait-time-seconds 8 & aws s3 mb s3://s1; sleep 4; health; (printf 'PUT /s1/slow HTTP/1.1\r\nHost: 127.0.0.1:4566\r\nContent-Length: 100\r\n\r\nabc'; sleep 40) | timeout 40 nc 127.0.0.1 4566 & sleep 1; aws s3 mb s3://s2; sleep 4; health; wait %2 2>/dev/null; fin
echo "=== 11 reset + persist"
bg $H serve --persist --state-file ./rr.json --persist-interval 1s; aws s3 mb s3://rr; sleep 2; curl -s -X POST http://127.0.0.1:4566/_cloudemu/reset; sleep 2; fin; bg $H serve --persist --state-file ./rr.json; echo "buckets: $(buckets)"; fin
echo "=== 12 enforce-auth start + snapshot"
p $H start --enforce-auth; p $H status; p $H snapshot save x; p $H doctor; p $H delete
exit 0
