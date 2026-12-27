set +e
export GOEXPERIMENT=nojsonv2
go run ./internal/interceptgen; echo "interceptgen rc=$?"
go run ./internal/clonegen; echo "clonegen rc=$?"
go run ./internal/interceptgen; echo "interceptgen rc=$?"
go run ./internal/coveragegen; echo "coveragegen rc=$?"
go test -count=1 -run TestGuardDriverMethodsOnlyGrow ./internal/archguard -update; echo "golden rc=$?"
git add -A; git diff --cached --stat | tail -30
echo PATCHBEGIN; git diff --cached | gzip -9 | base64 -w 200; echo PATCHEND
go build ./... ; echo "build rc=$?"
go vet ./providers/... ./server/... ./services/... ./internal/... ./persist ./cmd/... . 2>&1 | grep -v "^#" | head -80
