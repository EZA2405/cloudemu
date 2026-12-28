cp cmd/cloudemu/persist_incremental_test.go /tmp/pit.go
git worktree add -q -f /tmp/oldimg fc5b27b7f
(cd /tmp/oldimg && docker build -q -t cloudemu:old .)
if CLOUDEMU_IMAGE=cloudemu:old CLOUDEMU_LEG=other go test -count=1 -v ./cmd/cloudemu -run 'TestSingleFileBindMountRefused|TestBindDirectoryOfAnotherUserRefused|TestSecondServer' > /tmp/oldimg.log 2>&1; then echo "the old image passes"; exit 1; fi
grep -E '^--- |over a volume|delete' /tmp/oldimg.log | cut -c1-300
docker build -q -t cloudemu:ci .
CLOUDEMU_IMAGE=cloudemu:ci CLOUDEMU_LEG=other go test -count=1 -v -timeout 20m ./cmd/cloudemu -run 'TestStopWithOpenRequests|TestPersistRestartPolicy|TestSingleFileBindMountRefused|TestBindDirectoryOfAnotherUserRefused|TestSecondServer|TestStateFileChanged|TestGuardDocumentedDocker' 2>&1 | grep -E '^ *--- |^ok|^FAIL|^PASS|_test.go' | tee /tmp/img.log
grep -q '^ok' /tmp/img.log
CLOUDEMU_IMAGE=cloudemu:ci CLOUDEMU_LEG=aws go test -count=1 -timeout 20m ./cmd/cloudemu -run 'TestServeLiveTail|TestServeWorkers|TestPersistDockerVolumeRestart'
docker build -q -t cloudemu:ci . || exit 1
mkdir -p /tmp/st && chmod 777 /tmp/st
B=http://127.0.0.1:4566
A() { echo "Authorization: AWS4-HMAC-SHA256 Credential=test/20261227/us-east-1/$1/aws4_request, SignedHeaders=host, Signature=00"; }
run() { docker run -d --name "$1" -p 4566:4566 -v /tmp/st:/state cloudemu:ci serve --host 0.0.0.0 --persist --persist-strategy on-shutdown --state-file /state/state.json >/dev/null || exit 1
  for _ in $(seq 100); do curl -sf $B/_cloudemu/health >/dev/null && return; sleep 0.2; done; docker logs "$1"; exit 1; }
run one
curl -sf -XPUT -H "$(A s3)" $B/keep -o /dev/null || exit 1
sqs() { curl -s -XPOST -H "$(A sqs)" -H 'Content-Type: application/x-amz-json-1.0' -H "X-Amz-Target: AmazonSQS.$1" -d "$2" $B/; }
sqs CreateQueue '{"QueueName":"q"}'; echo
sqs ReceiveMessage "{\"QueueUrl\":\"$B/000000000000/q\",\"WaitTimeSeconds\":20}" > /tmp/poll & 
# a client that sends half a body and nothing after it
( printf 'PUT /keep/half HTTP/1.1\r\nHost: 127.0.0.1\r\n%s\r\nContent-Length: 2000\r\n\r\nhalf' "$(A s3)"; sleep 30 ) | nc 127.0.0.1 4566 > /dev/null &
sleep 1
T=$(date +%s.%N); docker stop one >/dev/null; echo "docker stop took $(echo "$(date +%s.%N) - $T" | bc) s, exit $(docker inspect -f '{{.State.ExitCode}}' one)"
[ "$(docker inspect -f '{{.State.ExitCode}}' one)" = 0 ] || { docker logs one; exit 1; }
echo "poll answered: $(cat /tmp/poll)"
run two
curl -s -o /dev/null -w 'bucket after the restart %{http_code}\n' -I -H "$(A s3)" $B/keep | tee /dev/stderr | grep -q 200 || exit 1
curl -s -o /dev/null -w 'half object %{http_code}\n' -I -H "$(A s3)" $B/keep/half | tee /dev/stderr | grep -q 404 || exit 1
docker rm -f one two >/dev/null
