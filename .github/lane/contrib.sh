for m in contrib/*/go.mod; do d=$(dirname $m); (cd $d && go build ./... && go vet ./...) && echo "ok $d" || { echo "BAD $d"; rc=1; }; done;echo "rc ${rc:-0}";
