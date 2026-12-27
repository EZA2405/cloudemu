golangci-lint run --timeout=20m --new-from-rev=b0418769208956813c0d9b8ab2e678d6a31d7ad9 ./cmd/... ./persist/... ./internal/... ./server/serverkit ./server/admin ./server/serveflags ./providers/aws/ecr ./providers/aws/lambda ./providers/azure/functions ./providers/gcp/cloudfunctions
cd contrib/terraform && golangci-lint run --timeout=20m --new-from-rev=b0418769208956813c0d9b8ab2e678d6a31d7ad9 .
