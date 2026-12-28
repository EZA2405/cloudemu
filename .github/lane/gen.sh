go generate ./...
go run ./internal/compatgen
git status --short | grep -v "docs/" ; test -z "$(git diff --name-only -- docs/coverage/coverage.json docs/compat/compat.json)"
echo B64START; git add -N docs/coverage docs/compat; git diff --binary -- docs/coverage docs/compat | gzip -9 | base64 -w 200; echo B64END
