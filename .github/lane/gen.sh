set +e
go run ./internal/clonegen; go run ./internal/interceptgen
git diff | gzip -9 | base64 -w 0 | sed 's/^/PATCH1 /'; echo
go build ./... 2>&1 | head -150
go vet ./... 2>&1 | grep -v '^#' | head -300
exit 0
