set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
rc=0
for i in $(seq ${N:-1}); do
CLOUDEMU_HEAVY=1 CLOUDEMU_SCALE=1 CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -timeout 25m -run "${ROWS:-TestServeScale}" ./cmd/cloudemu > /tmp/j.log 2>&1 || { rc=$?; grep -vE "^time=" /tmp/j.log | tail -60 | cut -c1-300; }
grep -E "^ *---|^ok|^FAIL" /tmp/j.log || true
done
lscpu | grep "Model name"
go test -run '^$' -bench BenchmarkSaveCPU -benchtime 30x -count 5 -benchmem ./server/serverkit | grep -E "Benchmark|ok"
exit $rc
