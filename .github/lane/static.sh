r=0
go build ./... || r=1
go vet ./cmd/cloudemu ./providers/azure/... ./server/azure/... ./services/kusto/... || r=1
golangci-lint run --timeout=9m --new-from-rev=d134e7a0b ./cmd/cloudemu ./providers/azure ./providers/azure/kusto/... ./server/azure ./server/azure/kusto/... ./services/kusto/... || r=1
f=$(gofmt -l $(git diff --name-only d134e7a0b -- '*.go')); test -z "$f" || { echo "gofmt: $f"; r=1; }
exit $r
