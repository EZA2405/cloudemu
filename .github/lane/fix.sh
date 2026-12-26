go build ./cmd/cloudemu ./server/azure ./providers/azure
go run ./internal/interceptgen
go run ./internal/coveragegen
go test -count=1 -run TestErrorsGolden ./server/azure/kusto -update || true
go test -count=1 -run 'DriverAPI' ./internal/archguard -update || true
echo "=====PATCH"; git diff --binary; echo "=====END"
r=0
go vet ./providers/azure/kusto ./server/azure/kusto ./server/azure ./cmd/cloudemu || r=1
go test -count=1 ./providers/azure/kusto ./server/azure/kusto ./server/azure || r=1
go test -race -count=1 ./providers/azure/kusto || r=1
exit $r
