set -e
sed -i 's/^const maxOperations = 50000/const maxOperations = 10000/' providers/azure/azure.go
grep -n '^const maxOperations = 10000' providers/azure/azure.go
CLOUDEMU_SCALE=1 CLOUDEMU_HEAVY=1 CLOUDEMU_LEG=other go test -v -count=1 -timeout 20m ./cmd/cloudemu -run TestServeScale/J09
