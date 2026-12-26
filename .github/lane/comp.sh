set +e
go run ./internal/clonegen; go run ./internal/interceptgen
go build ./... 2>&1 | head -150
go vet ./... 2>&1 | grep -v '^#' | head -300
exit 0
