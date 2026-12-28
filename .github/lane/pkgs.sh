go test -count=1 ./services/storage/... ./providers/aws/s3 ./providers/azure/blobstorage ./providers/gcp/gcs ./providers/oci/objectstorage ./internal/snapshot ./internal/memstore ./persist/... ./config ./server/serverkit ./features/timetravel ./server/aws/s3 ./services/networking/... ./features/topology ./providers/oci/vcn ./providers/azure/vnet ./providers/gcp/vpc ./providers/aws/vpc ./server/azure/vnet ./server/gcp/vpc ./server/aws/ec2 ./providers/aws/ec2 .
go test -race -count=1 ./providers/aws/s3 ./services/storage/storageengine
go test -count=1 -run TestGoldenStateRestores ./cmd/cloudemu
