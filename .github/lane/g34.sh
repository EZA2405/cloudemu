bad=0; T=$(git rev-parse HEAD); B=$(git merge-base HEAD origin/arch/pr3)
for c in $(git rev-list --reverse $B..$T --grep='^Plan-Item:' | awk 'NR==3 || NR==4'); do git checkout -q -f $c; echo "=== $(git log -1 --format='%h %s')"
go build ./... || bad=1
go test -count=1 ./internal/archguard ./internal/coveragegen ./providers ./server/wire/gcprest ./internal/servetest/runcheck ./server/serverkit/... ./providers/gcp ./providers/gcp/gcs ./providers/gcp/vpc ./providers/gcp/resourcemanager ./server/gcp ./server/gcp/vpc ./server/gcp/compute ./providers/oci/... ./server/oci/... ./features/topology/... 2>&1 | grep -v '^ok\|no test files' | cut -c1-400; [ ${PIPESTATUS[0]} = 0 ] || bad=1; done; exit $bad
