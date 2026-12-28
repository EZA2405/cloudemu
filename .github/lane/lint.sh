git fetch -q origin arch/pr3 || true
golangci-lint run --timeout=20m --new-from-rev=ff1e6adaf ./services/compute/... ./services/eventbus/... ./providers/gcp/compute/... ./providers/gcp ./providers/azure/eventgrid/... ./providers/azure ./server/gcp/compute/... ./server/gcp ./server/gcp/gke/... ./server/azure/eventgrid/... ./server/azure
