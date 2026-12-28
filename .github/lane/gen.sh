set +e; set +o pipefail
go generate ./... >/tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
go build ./... 2>&1 | head -60
go test -count=1 ./internal/archguard -update 2>&1 | grep -v '^ok' | cut -c1-700 | head -70
echo "@@GOLD"; git ls-files -o -m --exclude-standard | grep '_gen.go\|^docs/coverage\|archguard/testdata' | while read f; do [ -f "$f" ] && echo "$f"; done | tar czf - -T - | base64 -w0; echo; echo "@@GOLDEND"
true
