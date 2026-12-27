set +e
export GOEXPERIMENT=nojsonv2
r(){ echo "+ $*"; "$@" > /tmp/p3aws-step.log 2>&1; rc=$?; if [ $rc = 0 ]; then tail -3 /tmp/p3aws-step.log; else grep -v "^ok\|no test files\|^=== \|^--- PASS\|^go: down" /tmp/p3aws-step.log | head -${N:-80}; fi; echo "  rc=$rc"; }
r go run ./internal/interceptgen
r go run ./internal/clonegen
r go run ./internal/coveragegen
r go test -count=1 -run TestGuardDriverMethodsOnlyGrow ./internal/archguard -update
git add -A; echo PATCHBEGIN; git diff --cached | gzip -9 | base64 -w 200; echo PATCHEND
r go build ./...
r go vet ./...
r go test -count=1 ./internal/archguard/... ./internal/clonegen/... ./internal/interceptgen/... ./internal/coveragegen/... 
r go test -count=1 ./providers/aws/... ./providers/kubernetes/... ./providers/gcp/gke/... ./providers/azure/aks/... ./providers/azure/aro/... ./providers/openshift/...
r go test -count=1 ./server/aws/... ./server/kubernetes/... ./server ./server/gcp
r go test -count=1 ./services/... ./persist
exit 0
