go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
set +e
sudo mkdir -p /mnt/st; sudo mount -t tmpfs -o size=24m,mode=777 tmpfs /mnt/st
/tmp/cloudemu serve --quiet --providers aws --aws-port 4999 --k8s-port "" --persist --persist-strategy on-request --state-file /mnt/st/state.json > /tmp/serve.log 2>&1 &
P=$!; sleep 3
B=http://127.0.0.1:4999
A="Authorization: AWS4-HMAC-SHA256 Credential=test/20261227/us-east-1/s3/aws4_request, SignedHeaders=host, Signature=00"
curl -s -XPUT -H "$A" "$B/bkt" -w 'bucket %{http_code} put\n' -o /dev/null
ok() { [ "$(curl -s -o /dev/null -w "%{http_code}" $B/_cloudemu/health)" = 200 ] || { echo "$1 NOT SAVED"; BAD=1; }; }
put() { head -c $1 /dev/urandom > /tmp/body; curl -s -o /dev/null -w "$2 put %{http_code}\n" -XPUT -H "$A" --data-binary @/tmp/body "$B/bkt/k"; sleep 3; echo "$2 used $(df --output=used -k /mnt/st | tail -1)k files $(find /mnt/st -type f | wc -l) health $(curl -s -w ' %{http_code}' $B/_cloudemu/health | cut -c1-260)"; }
put 8000000 v1-8MB; put 8000000 v2-8MB; put 20000000 v3-20MB-too-big; put 8000000 v4-8MB; ok v4; put 8000000 v5-8MB; ok v5; put 1000 v6-1KB
sleep 8; echo "8 s later: $(curl -s -w ' %{http_code}' $B/_cloudemu/health | cut -c1-260)"
curl -s $B/_cloudemu/health | grep -q "\"status\":\"ok\"\|healthy\"" ; curl -s -o /dev/null -w "%{http_code}" $B/_cloudemu/health | grep -q 200 || BAD=1
kill -TERM $P; wait $P; echo "exit $?"; tail -3 /tmp/serve.log | cut -c1-400
/tmp/cloudemu serve --quiet --providers aws --aws-port 4999 --k8s-port "" --persist --persist-strategy manual --state-file /mnt/st/state.json > /tmp/serve2.log 2>&1 &
P=$!; sleep 3; curl -s -H "$A" "$B/bkt/k" | sha256sum; sha256sum /tmp/body; echo "after restart used $(df --output=used -k /mnt/st | tail -1)k"; kill -9 $P
grep -c 'no space left' /tmp/serve.log
[ -z "$BAD" ] || exit 1

