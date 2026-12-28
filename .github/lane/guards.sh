go build ./...
test -z "$(gofmt -l providers server internal services)"
go run ./internal/interceptgen
git diff --exit-code
go test -count=1 ./internal/archguard ./providers/gcp
go test -count=1 -run 'TestUnlockEffectsSDK' ./server/gcp/gcs ./server/gcp/pubsub ./server/gcp/cloudsql ./server/gcp/alloydb ./server/gcp/gke ./server/gcp/artifactregistry ./server/gcp/cloudlogging
