go test -race -count=1 ./features/topology ./providers/azure/vnet ./providers/gcp/vpc ./providers/aws/vpc ./providers/oci/vcn ./server/azure/vnet
go test -count=1 ./persist ./server/serverkit
