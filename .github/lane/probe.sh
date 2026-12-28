go test -count=1 -v -run TestRev ./server/gcp/firestore ./server/gcp/monitoring
go test -count=1 ./internal/pagination ./server/aws/batch ./server/aws/ecs ./server/aws/ecr ./server/aws/acm ./server/aws/vpclattice ./server/gcp/firestore ./server/gcp/monitoring ./server/gcp/spanner ./server/gcp/pubsub ./server/gcp/secretmanager ./server/azure/blobstorage ./server/oci/objectstorage
