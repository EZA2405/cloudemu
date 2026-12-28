export GOCACHE=$HOME/expcache; mkdir -p $GOCACHE; unset GOFLAGS
s1="$(go list ./... | awk 'NR%6==1')"
T() { local n="$1"; shift; local t=$SECONDS rc=0; "$@" > /tmp/o.log 2>&1 || rc=$?; echo "TIME $((SECONDS-t))s rc=$rc $n compile=$(grep -cE '/compile (.* )?-o' /tmp/o.log) vet=$(grep -cE '/vet .*vet.cfg' /tmp/o.log) link=$(grep -cE '/link (.* )?-o' /tmp/o.log) cache=$(du -sm $GOCACHE | cut -f1)MB"; [ $rc = 0 ] || tail -5 /tmp/o.log; }
P() { for k in a d; do echo "  -$k files: $(find $GOCACHE -name "*-$k" | wc -l) $(find $GOCACHE -name "*-$k" -size +20M | wc -l) over 20M"; done; }
go mod download
B() { find $GOCACHE -name "*-d" -size +20M -newer /tmp/mark -printf '%s %p\n' | sort -rn | awk '{t+=$1} NR<=14 {print} END {print NR, t/1e6 "MB"}' | while read a b; do if [ -f "$b" ]; then echo "  $((a/1000000))MB $(head -c 8 "$b" | tr -c '[:print:]' .) $(grep -aoE 'path	[a-z0-9./_-]+|"BuildID"|github.com/[a-zA-Z0-9./_-]+' "$b" | head -1)"; else echo "  $a files $b"; fi; done; find $GOCACHE -name '*-d' -newer /tmp/mark -printf '%s\n' | awk '{b=$1>2e7?"20M+":$1>5e6?"5M+":$1>1e6?"1M+":"small"; n[b]++; t[b]+=$1} END {for(k in n) print "  ",k,n[k],t[k]/1e6 "MB"}'; }
p="$(printf './server/gcp/%s ' pubsub gkehub fcm iam) ./server/aws/sqs ./server/azure/sql"
touch /tmp/mark; T "vet" go vet -x $p; B
sleep 1; touch /tmp/mark; T "test nocover" go test -x -count=1 -vet=off -ldflags=-w -exec true $p; B
sleep 1; touch /tmp/mark; T "test cover" go test -x -count=1 -vet=off -ldflags=-w -exec true -coverprofile=/tmp/c.out $p; B
grep -E ' # internal' /tmp/o.log | tail -3 | cut -c1-300
sleep 1; touch /tmp/mark; T "test cover ./server" go test -x -count=1 -vet=off -ldflags=-w -exec true -coverprofile=/tmp/c.out ./server; B
