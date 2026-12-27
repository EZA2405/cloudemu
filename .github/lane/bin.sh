set +e +o pipefail
go build -o /tmp/cloudemu ./cmd/cloudemu && CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=50m ./cmd/cloudemu > /tmp/c.log 2>&1 || rc=1
grep -E '^ *--- FAIL|_test.go:|^(ok|FAIL|panic)' /tmp/c.log | cut -c1-300 | tail -100
go generate ./... && go run ./internal/compatgen; x=$?; echo "gen exit $x"; [ $x = 0 ] || rc=1
git status --short | grep -v lane; git diff --exit-code --stat -- . ':!.github' || rc=1
exit ${rc:-0}
