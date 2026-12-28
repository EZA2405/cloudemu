go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu CLOUDEMU_LEG=aws CLOUDEMU_HEAVY=1
go test -c -o /tmp/ce.test ./cmd/cloudemu
cd cmd/cloudemu
for i in 1 2 3 4; do t=$SECONDS; /tmp/ce.test -test.run '^TestServeStateRoundTrip$' > /tmp/o.log 2>&1 && r=ok || { r=RED; grep -A6 -- '--- FAIL' /tmp/o.log | head -40; }; echo "parallel=4 run $i: $((SECONDS-t))s $r"; done
t=$SECONDS; /tmp/ce.test -test.parallel 1 -test.run '^TestServeStateRoundTrip$' > /tmp/o.log 2>&1 && r=ok || r=RED; echo "parallel=1: $((SECONDS-t))s $r"
t=$SECONDS; go test -race -count=1 -run '^TestServeStateRoundTrip$' . > /tmp/o.log 2>&1 && r=ok || { r=RED; tail -40 /tmp/o.log; }; echo "race: $((SECONDS-t))s $r"
