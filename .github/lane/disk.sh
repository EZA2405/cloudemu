go test -count=1 -v -run 'TestGateFailedSavesGrow|TestGatePartialSeed' ./server/serverkit 2>&1 | grep -E 'GATE|^(---|ok|FAIL|#)|zz_' | cut -c1-400
go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
set +e
sudo mkdir -p /mnt/st; sudo mount -t tmpfs -o size=24m,mode=777 tmpfs /mnt/st
/tmp/cloudemu serve --quiet --providers gcp --gcp-port 4999 --k8s-port "" --persist --persist-strategy on-request --state-file /mnt/st/state.json > /tmp/serve.log 2>&1 &
P=$!; sleep 3
B=http://127.0.0.1:4999
curl -s -XPOST "$B/storage/v1/b?project=cloudemu-local" -d '{"name":"b"}' -H 'Content-Type: application/json' -o /dev/null
put() { head -c $1 /dev/urandom > /tmp/body; curl -s -o /dev/null -w "$2 put %{http_code}\n" -XPOST --data-binary @/tmp/body "$B/upload/storage/v1/b/b/o?uploadType=media&name=k"; sleep 3; echo "$2 used $(df --output=used -k /mnt/st | tail -1)k files $(find /mnt/st -type f | wc -l) health $(curl -s -w ' %{http_code}' $B/_cloudemu/health | cut -c1-260)"; }
put 8000000 v1-8MB; put 8000000 v2-8MB; put 20000000 v3-20MB-too-big; put 8000000 v4-8MB; put 8000000 v5-8MB
sleep 8; echo "8 s later: $(curl -s -w ' %{http_code}' $B/_cloudemu/health | cut -c1-260)"
kill -TERM $P; wait $P; echo "exit $?"; tail -3 /tmp/serve.log | cut -c1-400
/tmp/cloudemu serve --quiet --providers gcp --gcp-port 4999 --k8s-port "" --persist --persist-strategy manual --state-file /mnt/st/state.json > /tmp/serve2.log 2>&1 &
P=$!; sleep 3; curl -s "$B/storage/v1/b/b/o/k?alt=media" | sha256sum; sha256sum /tmp/body; echo "after restart used $(df --output=used -k /mnt/st | tail -1)k"; kill -9 $P
