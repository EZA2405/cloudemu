go build ./...
go vet ./cmd/cloudemu
go test -count=1 ./internal/archguard ./internal/servetest/runcheck ./providers/azure/blobstorage ./providers/oci/objectstorage ./server/azure/blobstorage/... ./server/oci/objectstorage ./server/serverkit ./persist/... ./providers/gcp/gcs ./providers/azure/vnet ./providers/gcp/vpc ./features/topology .
go generate .
git status --short
golangci-lint run --timeout=9m --new-from-rev=d2e5050e8 ./providers/azure/blobstorage ./providers/oci/objectstorage ./providers/gcp/gcs ./services/storage/... ./server/serverkit
