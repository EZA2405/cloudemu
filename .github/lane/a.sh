go build ./...
go test -count=1 ./internal/archguard ./providers/gcp ./providers/gcp/gcs
go test -count=5 -run TestCIRunsExactCommandsCatches ./internal/archguard
go test -count=1 ./persist -run TestGuard
go generate ./...
git diff --exit-code
go test -count=1 ./server/gcp/gcs ./server/gcp/pubsub ./server/gcp/cloudsql ./server/gcp/alloydb ./server/gcp/gke ./server/gcp/artifactregistry ./server/gcp/cloudlogging
