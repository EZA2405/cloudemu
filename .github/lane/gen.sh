go build ./... || true
go run ./internal/interceptgen; go run ./internal/clonegen; go run ./internal/interceptgen; go run ./internal/clonegen
go run ./internal/coveragegen
go build ./...
go test -count=1 ./internal/archguard -update || true
echo PATCHSTART; git diff | gzip -9 | base64 -w 200; echo PATCHEND
go test -count=1 ./internal/archguard/... ./persist || true
go vet ./...
