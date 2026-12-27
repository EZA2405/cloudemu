go test -count=1 ./server/azure/... 2>&1 | grep -v "^ok|no test files" | head -c 900000
