export GOEXPERIMENT=nojsonv2
go run ./internal/interceptgen; echo "interceptgen rc=$?"
go run ./internal/clonegen; echo "clonegen rc=$?"
go run ./internal/interceptgen; echo "interceptgen rc=$?"
go run ./internal/coveragegen; echo "coveragegen rc=$?"
go test -count=1 -run TestGuardDriverMethodsOnlyGrow ./internal/archguard -update; echo "golden rc=$?"
git add -A; git diff --cached --stat | tail -30
echo PATCHBEGIN; git diff --cached | gzip -9 | base64 -w 200; echo PATCHEND


r(){ echo "+ $*"; "$@" > /tmp/p3aws-step.log 2>&1; rc=$?; [ $rc = 0 ] && tail -3 /tmp/p3aws-step.log || grep -v "^ok\|no test files\|^=== \|^--- PASS" /tmp/p3aws-step.log | head -${N:-60}; echo "  rc=$rc"; }
r go build ./...
r go test -count=1 ./services/emr/... ./providers/aws/emr ./providers/aws ./server/aws/emr ./internal/interceptgen/...
r go test -race -count=1 ./providers/aws/emr
r go test -count=1 -run EMR ./persist
r go test -count=1 ./internal/archguard/...
r go vet ./providers/aws/emr ./server/aws/emr
r golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./services/emr/... ./providers/aws/emr/... ./server/aws/emr/... ./providers/aws ./server/aws
