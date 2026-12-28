set -e
git log --oneline | head -12
head=$(git rev-parse HEAD)
for c in $(git rev-list --reverse 2963b0b49..HEAD); do
  git checkout -q --force $c
  echo "== $c $(git log -1 --format=%s)"
  go vet ./providers/oci/... ./server/oci/... ./server/serverkit ./seed ./internal/ocierr
  go test ./server/oci ./internal/archguard
done
git checkout -q --force $head
