set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
export CLOUDEMU_BIN=/tmp/cloudemu
go test -c -o /tmp/new.test ./cmd/cloudemu
git show origin/arch/pr3:cmd/cloudemu/golden_state_test.go > cmd/cloudemu/golden_state_test.go
go test -c -o /tmp/old.test ./cmd/cloudemu
cd cmd/cloudemu
# the old code fails in the second before the golden is another whole minute old (second 15): start there, three times
fails=0
for i in 1 2 3; do
  while [ "$(date +%-S)" != 12 ]; do sleep 0.2; done
  /tmp/old.test -test.run 'TestGoldenStateRestores$' -test.count=7 > /tmp/old.log 2>&1 || { fails=$((fails+1)); grep -m1 LastEvaluatedAt /tmp/old.log; }
done
echo "OLD CODE: $fails of 3 rounds red"
[ $fails -gt 0 ]
for i in 1 2 3; do
  while [ "$(date +%-S)" != 12 ]; do sleep 0.2; done
  /tmp/new.test -test.run 'TestGoldenStateRestores$' -test.count=7 > /tmp/new.log 2>&1 || { tail -20 /tmp/new.log; exit 1; }
done
echo "NEW CODE: 3 rounds green"
# every second of a minute
/tmp/new.test -test.run 'TestGoldenStateRestores$' -test.count=120 > /tmp/new.log 2>&1 || { tail -20 /tmp/new.log; exit 1; }
tail -1 /tmp/new.log; echo "NEW CODE: 120 repeats green"
