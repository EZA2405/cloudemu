go vet $(go list ./...)
go test -count=1 ./server/azure/synapse
