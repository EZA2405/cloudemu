set +e; set +o pipefail
D=$(git diff --name-only 4aa9dcf71 -- '*.go' | xargs -n1 dirname | sort -u | sed 's#^#./#' | grep -v 'server/azure$')
go test -race -count=1 $D 2>&1 | grep -v 'no test files\|WARN\|^ok' | cut -c1-300 | tail -60
echo "=== wire"; go test -count=1 ./server/wire/... ./server/azure ./persist/... ./seed/... ./cmd/... . 2>&1 | grep -v 'no test files\|WARN' | cut -c1-300 | tail -40
true
