# $PK packages to test
rm -f $(git ls-files | grep intercept_gen.go | xargs grep -l "AccountExists"); go generate ./... >/tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
go build ./... 2>&1 | head -60
go vet ./providers/azure/... ./server/azure/... ./services/... 2>&1 | grep -v '^#' | head -60
go test -count=1 ./server/azure -run 'TestRefusalsGolden' 2>&1 | grep -v '^ *---* PASS' | cut -c1-500 | head -80
go test -count=1 ./providers/azure/... ./server/azure/... ./services/compute/... ./services/dns/... ./services/resourcegroups/... ./services/subscriptions/... . 2>&1 | grep -v '^ok\|no test files\|^=== \|^    --- PASS' | cut -c1-400 | head -120
go test -count=1 ./internal/archguard -update 2>&1 | grep -v '^ok' | cut -c1-600 | head -60
echo "@@GOLD"; git ls-files -o -m --exclude-standard | grep '_gen.go\|^docs/coverage\|archguard/testdata' | while read f; do [ -f "$f" ] && echo "$f"; done | tar czf - -T - | base64 -w0; echo; echo "@@GOLDEND"
