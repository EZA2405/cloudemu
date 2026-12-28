go test -count=1 -timeout 4m ./server/gcp/gcs ./services/storage/storageengine
go build ./...
go vet ./cmd/cloudemu ./server/gcp/gcs
go test -count=1 -timeout 8m ./internal/archguard ./internal/servetest/runcheck ./providers/aws/s3 ./providers/azure/blobstorage ./providers/gcp/gcs ./providers/oci/objectstorage ./server/aws/s3 ./server/azure/blobstorage ./server/oci/objectstorage ./services/storage/... ./internal/snapshot ./internal/memstore ./features/timetravel
go test -count=1 -timeout 12m ./server/serverkit ./persist/... ./config
go generate .
test -z "$(git status --short)"
golangci-lint run --timeout=9m --new-from-rev=HEAD~1 ./server/gcp/gcs ./services/storage/... ./server/serverkit ./providers/azure/blobstorage ./providers/oci/objectstorage ./providers/gcp/gcs
