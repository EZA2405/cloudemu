go test -count=1 ./internal/archguard/... ./persist -run TestGuard
go test -count=1 ./persist ./internal/archguard/... ./internal/clonegen/...
go test -count=1 ./providers ./providers/aws ./providers/azure ./providers/gcp
go test -count=1 ./server/azure/... ./server/gcp/loadbalancer ./server/gcp/resourcemanager ./server/aws/ecr ./server/serverkit
