go run ./internal/clonegen && cat services/aks/driver/clone_gen.go
go test -count=1 ./providers/kubernetes ./providers/openshift/ocm ./server/openshift/ocm ./server/kubernetes ./providers/azure/aks ./server/azure/aks ./internal/lifecycle/... ./providers/aws/sfn/... ./server/aws/sfn ./server/aws/ecr
