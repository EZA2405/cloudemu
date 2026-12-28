go run ./internal/interceptgen || true
go vet ./services/compute/... ./services/eventbus/... ./providers/gcp/... ./providers/azure/... ./server/gcp/... ./server/azure/... ./cmd/... . || true
go generate ./... || true
go test ./internal/archguard -run TestGuardDriverMethodsOnlyGrow -update || true
git add -A; echo "@@PATCH"; git diff --cached HEAD --binary | gzip -9 | base64 -w 200; echo "@@PATCHEND"
go build ./...
go vet ./services/compute/... ./services/eventbus/... ./providers/gcp/... ./providers/azure/... ./server/gcp/... ./server/azure/... ./cmd/... .
go test ./providers/azure/eventgrid ./providers/gcp/compute ./providers/gcp ./providers/azure ./server/azure ./server/gcp ./server/gcp/gke ./server/azure/eventgrid ./server/gcp/compute ./services/compute/... ./services/eventbus/... ./internal/interceptgen/... ./internal/archguard ./internal/coveragegen/... ./internal/clonegen/... 2>&1 | grep -v "no test files"
