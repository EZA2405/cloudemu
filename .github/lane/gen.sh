go run ./internal/clonegen || true
go run ./internal/interceptgen || true
go build ./... || true
go generate ./... || true
git status --short
echo "@@PATCH"; git add -A; git diff --cached HEAD --binary | gzip -9 | base64 -w 200; echo "@@PATCHEND"
go build ./...
