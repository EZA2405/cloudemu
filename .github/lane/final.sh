go run ./internal/compatgen; echo "compatgen exit $?"
go generate ./...
go test ./internal/archguard -run TestGuardDriverMethodsOnlyGrow -update
git status --short
echo "@@PATCH"; git diff HEAD --binary | gzip -9 | base64 -w 200; echo "@@PATCHEND"
go build ./...
go test ./internal/... ./services/compute/... ./services/eventbus/... ./providers/azure/eventgrid ./providers/gcp/compute ./providers/gcp ./providers/azure ./server/azure ./server/gcp ./server/gcp/gke ./server/azure/eventgrid ./server/gcp/compute ./persist/... .
