go test -count=1 . $(git grep -l persisttest -- 'server/*' | grep _test.go | xargs -n1 dirname | sort -u | sed 's|^|./|')
cd contrib/server && go vet . && go test -count=1 -run Restore .
