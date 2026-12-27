go test -count=1 -skip 'TestServe|TestCLI' ./server/kubernetes ./providers/kubernetes ./server ./server/aws ./server/azure ./server/gcp ./server/oci ./server/serverkit ./persist
go test -count=1 ./server/aws/eks/... ./server/azure/aks/... ./server/azure/aro/... ./server/gcp/gke/... ./server/openshift/... ./providers/aws/eks/... ./providers/azure/aks/... ./providers/azure/aro/... ./providers/gcp/gke/... ./internal/servetest
go test -count=1 -run 'TestGoldenState|TestGuard' ./cmd/cloudemu
go test -count=1 ./internal/archguard/...
go test -count=1 ./providers -run TestGuard
