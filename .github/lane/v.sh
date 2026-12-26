set +e
git add -A .
go run ./internal/interceptgen; git diff --stat
go vet ./cmd/cloudemu ./providers/oci/... ./server/oci/... ./providers/openshift/... ./server/serverkit/... ./internal/... 2>&1 | grep -v '^#' | head -100
go generate ./... 2>&1 | tail -20
(cd contrib/server && go mod tidy); go mod tidy
git diff --binary > /tmp/p; gzip -9 < /tmp/p | base64 -w 3000 | sed 's/^/PATCH1 /'; echo
for m in contrib/*/; do [ -f $m/go.mod ] || continue; (cd $m && echo "== $m" && go build ./... && go vet ./...) 2>&1 | tail -20; done
go test -count=1 ./internal/archguard/... 2>&1 | grep -v '^ok\|^PASS\|^=== ' | cut -c1-600 | head -150
go test -count=1 ./persist ./providers -run TestGuard 2>&1 | cut -c1-600 | head -80
go test -count=1 ./internal/servetest/runcheck ./internal/interceptgen ./internal/clonegen ./internal/coveragegen 2>&1 | cut -c1-500 | tail -40
exit 0
