go vet ./cmd/cloudemu
go test -race -count=1 ./services/storage/... ./providers/aws/s3 ./providers/azure/blobstorage ./providers/gcp/gcs ./providers/oci/objectstorage ./internal/snapshot ./internal/memstore ./server/serverkit ./features/timetravel
go test -count=1 ./persist/... ./config ./internal/archguard
cd contrib/realengine && go vet ./... && go test -count=1 ./blobstore
cd contrib/server && go vet . && go test -count=1 .
