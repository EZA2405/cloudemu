set +e; set +o pipefail
rm -f /tmp/x; go run ./internal/interceptgen 2>&1 | tail -5
go generate ./... >/tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
go build ./... 2>&1 | head -40
go vet ./providers/azure/... ./server/azure/... ./services/... 2>&1 | grep -v '^#' | head -40
rm -rf /tmp/rg-gold; cp -r server/azure/testdata/refusals /tmp/rg-gold
go test -count=1 ./server/azure -run TestRefusalsGolden -update-refusals 2>&1 | grep -v '^ok' | tail -5
echo "refusals diff:"; diff -r /tmp/rg-gold server/azure/testdata/refusals | cut -c1-400 | head -40
cp /tmp/rg-gold/* server/azure/testdata/refusals/
go test -count=1 ./providers/azure/... ./server/azure/... ./services/compute/... ./services/networking/... ./seed/... ./persist/... . 2>&1 | grep -v '^ok\|no test files\|^=== \|PASS' | cut -c1-300 | head -80
go test -count=1 ./internal/archguard -update 2>&1 | grep -v '^ok' | cut -c1-500 | head -40
golangci-lint run --timeout=9m --new-from-rev=0fc8c259d ./providers/azure/vnet/... ./providers/azure/virtualmachines/... ./providers/azure ./server/azure/vnet/... ./server/azure/virtualmachines/... ./services/networking/... ./services/compute/... 2>&1 | grep -v warning | tail -40
echo "@@GOLD"; git ls-files -o -m --exclude-standard | grep '_gen.go\|^docs/coverage\|archguard/testdata' | while read f; do [ -f "$f" ] && echo "$f"; done | tar czf - -T - | base64 -w0; echo; echo "@@GOLDEND"
true
