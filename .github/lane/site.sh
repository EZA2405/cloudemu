go test -count=1 ./server/azure -run "TestFailedPreconditionSites$"
go test -count=1 ./cmd/cloudemu -run "TestServeWireErrors/azure/|TestGuard"
go test -count=1 ./internal/archguard/... ./server/wire/gcprest ./server/oci/objectstorage
go vet ./...
