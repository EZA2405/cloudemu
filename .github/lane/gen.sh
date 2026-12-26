set -e
go generate ./...
git status --short
test -z "$(git status --short)"
