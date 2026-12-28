set +e; set +o pipefail
go generate ./... >/tmp/gen.log 2>&1
go test -count=1 ./server/azure -run 'TestRefusalsGolden' 2>&1 | grep -v '^ *--- PASS' | cut -c1-600 | head -80
go test -count=1 ./server/azure/... 2>&1 | grep -v '^ok\|no test files\|^=== \|^ *--- PASS' | cut -c1-400 | head -120


echo '=== lint'
set +e; set +o pipefail
go generate ./... >/tmp/gen.log 2>&1
D=$(git diff --name-only 4aa9dcf71 -- '*.go'; git ls-files -o --exclude-standard '*.go'); P=$(for f in $D; do dirname ./$f; done | sort -u)
git cat-file -e 4aa9dcf71 || echo nobase
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71 $P 2>&1 | grep -v '^\s*$' | cut -c1-260 | tail -90

