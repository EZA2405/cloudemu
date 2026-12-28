export GOCACHE=$HOME/expcache; mkdir -p $GOCACHE; unset GOFLAGS
s1="$(go list ./... | awk 'NR%6==1')"
T() { local n="$1"; shift; local t=$SECONDS rc=0; "$@" > /tmp/o.log 2>&1 || rc=$?; echo "TIME $((SECONDS-t))s rc=$rc $n compile=$(grep -cE '/compile (.* )?-o' /tmp/o.log) vet=$(grep -cE '/vet .*vet.cfg' /tmp/o.log) link=$(grep -cE '/link (.* )?-o' /tmp/o.log) cache=$(du -sm $GOCACHE | cut -f1)MB"; [ $rc = 0 ] || tail -5 /tmp/o.log; }
P() { for k in a d; do echo "  -$k files: $(find $GOCACHE -name "*-$k" | wc -l) $(find $GOCACHE -name "*-$k" -size +20M | wc -l) over 20M"; done; }
go mod download
T "vet cold" go vet -x $s1; P
T "test nocover" go test -x -count=1 -vet=off -ldflags=-w -exec true $s1; P
grep -E '/compile (.* )?-o' /tmp/o.log | grep -oE -- ' -p [^ ]+' | sort | uniq -c | sort -rn | head -30
T "test cover" go test -x -count=1 -vet=off -ldflags=-w -exec true -coverprofile=/tmp/c.out $s1; P
grep -E '/compile (.* )?-o' /tmp/o.log | grep -oE -- ' -p [^ ]+' | sort | uniq -c | sort -rn | head -20
T "test cover again" go test -x -count=1 -vet=off -ldflags=-w -exec true -coverprofile=/tmp/c.out $s1; P
T "vet again" go vet -x $s1
T "test -vet=all cover" go test -x -count=1 -vet=all -ldflags=-w -exec true -coverprofile=/tmp/c.out $s1; P
