set +e
go run ./internal/clonegen; go run ./internal/interceptgen
git add -A . ; git diff --cached --binary > /tmp/p; gzip -9 < /tmp/p | base64 -w 3000 | sed 's/^/PATCH1 /'; echo
exit 0
