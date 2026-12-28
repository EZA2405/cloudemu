go run ./internal/interceptgen; go run ./internal/clonegen; go run ./internal/interceptgen; go test -count=1 ./providers/gcp/... ./server/gcp/... 2>&1 | grep -v "no test files\|^ok"
