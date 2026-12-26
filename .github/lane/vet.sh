set +e +o pipefail
go build ./... && go vet ./... 2>&1 | head -80; rc=${PIPESTATUS[0]}
for m in contrib/*/; do (cd $m; go vet ./... 2>&1 | head -20); done
go test -count=1 ./providers/... ./internal/... ./services/... 2>&1 | grep -v "no test files\|^ok" | cut -c1-300 | head -150
exit $rc
