set +e
bad=0; T=$(git rev-parse HEAD); base=$(git merge-base HEAD origin/arch/pr3)
for c in $(git rev-list --reverse $base..$T --grep='^Plan-Item:'); do
  git checkout -q -f $c; echo "=== $(git log -1 --format='%h %s')"
  go build ./... || bad=1
  go test -count=1 ./internal/archguard ./internal/coveragegen ./providers 2>&1 | cut -c1-400; [ ${PIPESTATUS[0]} = 0 ] || bad=1
done
go test -count=1 ./providers/gcp/iam ./server/gcp/iam ./providers/gcp/resourcemanager ./server/gcp/resourcemanager ./persist ./server/wire/... || bad=1
echo "bad=$bad"; exit $bad
