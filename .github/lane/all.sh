set +e; set +o pipefail
rm -f /tmp/x; go run ./internal/interceptgen 2>&1 | tail -5
go generate ./... >/tmp/gen.log 2>&1 || tail -20 /tmp/gen.log
go build ./... 2>&1 | head -40
go vet ./providers/azure/... ./server/azure/... ./services/... 2>&1 | grep -v '^#' | head -40
go test -count=1 ./server/azure -run TestRefusalsGolden 2>&1 | grep -v PASS | cut -c1-600 | head -60
go test -count=1 ./providers/azure/... ./server/azure/... ./services/compute/... ./services/networking/... ./seed/... ./persist/... . 2>&1 | grep -v '^ok\|no test files\|^=== \|PASS' | cut -c1-300 | head -80
go test -count=1 ./internal/archguard -update 2>&1 | grep -v '^ok' | cut -c1-500 | head -40
golangci-lint run --timeout=9m --new-from-rev=0fc8c259d ./providers/azure/vnet/... ./providers/azure/virtualmachines/... ./providers/azure ./server/azure/vnet/... ./server/azure/virtualmachines/... ./services/networking/... ./services/compute/... 2>&1 | grep -v warning | tail -40
echo "@@GOLD"; git ls-files -o -m --exclude-standard | grep '_gen.go\|^docs/coverage\|archguard/testdata' | while read f; do [ -f "$f" ] && echo "$f"; done | tar czf - -T - | base64 -w0; echo; echo "@@GOLDEND"
true
