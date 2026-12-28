go test -count=1 ./providers/azure/... 2>&1 | grep -v "no test files" | grep -v "^ok"; true
