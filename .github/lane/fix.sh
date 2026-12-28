set +e; set +o pipefail
go test -count=1 ./server/wire/azurearm -update 2>&1 | tail -5
echo "@@GOLD"; git ls-files -m | grep 'server/wire/azurearm/testdata' | tar czf - -T - | base64 -w0; echo; echo "@@GOLDEND"
go test -count=1 ./server/wire/azurearm ./internal/archguard ./providers/azure/... 2>&1 | grep -v 'no test files\|WARN\|^ok' | cut -c1-300 | tail -40
go generate ./... >/dev/null 2>&1; echo "after generate:"; git status --short | head
echo "=== done"
