go build ./...
go test -count=1 ./providers ./providers/gcp ./providers/gcp/gcs ./server/gcp ./server/gcp/gcs ./internal/archguard/... .
go test -count=1 -run TestGuard ./persist
go generate ./... && git diff --exit-code
