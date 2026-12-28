export GOCACHE=$HOME/expcache; mkdir -p $GOCACHE
T() { local n="$1"; shift; local t=$SECONDS rc=0; "$@" > /tmp/o.log 2>&1 || rc=$?; echo "TIME $((SECONDS-t))s rc=$rc $n cache=$(du -sm $GOCACHE | cut -f1)MB"; [ $rc = 0 ] || tail -5 /tmp/o.log; }
go mod download
T "race build all" go build -race ./...
grep -oE 'go test -race -count=1.*' .github/workflows/ci.yml | grep -v 'tree\|pkgs' > /tmp/lines
sed -i 's/go test -race -count=1/go test -race -count=1 -exec \/bin\/true/' /tmp/lines
T "race subset compile+link" bash /tmp/lines
T "race subset relink hot" bash /tmp/lines
T "pack" bash -c "tar -C $HOME -c expcache | zstd -q -T0 -3 -o /tmp/c.tzst"; ls -la /tmp/c.tzst
sed 's/ -exec \/bin\/true//' /tmp/lines > /tmp/lines2
T "race subset real, hot" env CLOUDEMU_SERVE=guards bash /tmp/lines2
