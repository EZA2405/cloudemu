set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu
run() { ( cd cmd/cloudemu && "$1" -test.run 'TestGoldenStateRestores$' -test.count="$2" > /tmp/run.log 2>&1 ) || { tail -40 /tmp/run.log | cut -c1-300; return 1; }; tail -2 /tmp/run.log; }
go test -c -o /tmp/cmd.test ./cmd/cloudemu
run /tmp/cmd.test 30
echo "30 GREEN ON THE NEW CODE"
# the state is one to two minutes old, so the alarm is due during the test
sed -i 's/time.Since(taken).Truncate(time.Minute))/time.Since(taken).Truncate(time.Minute) - time.Minute)/' cmd/cloudemu/golden_state_test.go
grep -q -- '- time.Minute)' cmd/cloudemu/golden_state_test.go
go test -c -o /tmp/cmd2.test ./cmd/cloudemu
run /tmp/cmd2.test 10
echo "10 GREEN ON THE NEW CODE WITH A DUE ALARM"
sed -i 's/"--tick-interval", "0"/"--tick-interval", "1s"/' cmd/cloudemu/golden_state_test.go
go test -c -o /tmp/cmd3.test ./cmd/cloudemu
cd cmd/cloudemu
if /tmp/cmd3.test -test.run 'TestGoldenStateRestores$' -test.count=20 > /tmp/old.log 2>&1; then echo "OLD FLAGS DID NOT FAIL"; exit 1; fi
grep -m4 LastEvaluatedAt /tmp/old.log | cut -c1-250
grep -c -- '^--- FAIL' /tmp/old.log
echo "OLD FLAGS FAIL AS EXPECTED"
