go test -count=1 . ./persist ./server/serverkit ./server/admin ./providers/operations ./services/operations/... ./features/intercept/... ./providers/azure ./providers/gcp ./providers/oci ./server/azure/... ./server/gcp ./server/oci
go test -race -count=1 ./providers/operations ./services/operations/... ./features/intercept/... ./persist ./server/serverkit
