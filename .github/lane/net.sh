go build ./...
go vet ./cmd/cloudemu ./services/networking/... ./providers/... ./server/azure/vnet
go test -count=1 ./internal/archguard ./internal/servetest/runcheck ./features/topology ./services/networking/... ./providers/aws/vpc ./providers/azure/vnet ./providers/gcp/vpc ./providers/oci/vcn ./server/azure/vnet ./server/aws/ec2
go generate .
test -z "$(git status --short)"
