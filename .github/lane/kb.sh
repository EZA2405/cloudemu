set +e; bad=0; T=$(git rev-parse HEAD); B=$(git merge-base HEAD origin/arch/pr3)
for c in $(git rev-list --reverse $B..$T --grep='^Plan-Item:' | awk 'NR>=4 && NR<=5'); do git checkout -q -f $c; echo "=== $(git log -1 --format='%h %s')"
go build ./... || bad=1; go vet ./cmd/cloudemu ./providers/gcp ./server/oci || bad=1
go test -count=1 ./internal/archguard ./internal/coveragegen ./providers ./providers/gcp ./providers/gcp/resourcemanager ./providers/oci/... ./server/oci/... ./server/wire/gcprest ./seed 2>&1 | grep -v '^ok\|no test files' | cut -c1-300; [ ${PIPESTATUS[0]} = 0 ] || bad=1; done; echo "end bad=$bad"; exit $bad
