go build ./...
test -z "$(gofmt -l providers server internal services)"
go generate ./...
git diff --exit-code
go test -count=1 ./internal/archguard ./providers/azure
go test -count=1 -run 'TestUnlockEffectsSDK' ./server/azure/blobstorage ./server/azure/acr ./server/azure/aks ./server/azure/mysqlflex ./server/azure/postgresflex ./server/azure/sql ./server/azure/servicebus ./server/azure/loganalytics
golangci-lint run --timeout=9m --new-from-rev=HEAD~1 ./providers/azure/... ./server/azure/... ./internal/archguard
