set +e; set +o pipefail
go generate ./... >/tmp/gen.log 2>&1
D=$(git diff --name-only 4aa9dcf71 -- '*.go'; git ls-files -o --exclude-standard '*.go'); P=$(for f in $D; do dirname ./$f; done | sort -u)
git cat-file -e 4aa9dcf71 || echo nobase
golangci-lint run --timeout=9m --new-from-rev=4aa9dcf71 $P 2>&1 | grep -v '^\s*$' | cut -c1-260 | tail -90
true
