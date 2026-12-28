# The new tests on the old code: they have to fail.
git fetch -q origin arch/pr3 2>/dev/null || true
B=$(git merge-base HEAD origin/arch/pr3)
git checkout -q $B -- providers/azure/dns/dns.go providers/azure/apimanagement/apimanagement.go providers/azure/apimanagement/children.go providers/azure/tablestorage/tablestorage.go providers/azure/cosmosdb/document.go providers/azure/virtualmachines/vm.go providers/azure/vnet/nat_gateway.go server/azure/dns/operations.go server/azure/apimanagement/errors.go server/azure/vnet/nat_gateway.go server/azure/vnet/network_interface.go server/wire/azurearm/azurearm.go
set +e
go vet ./server/azure ./cmd/cloudemu || { echo "tests do not compile"; exit 1; }
go test -count=1 ./server/azure -run TestFailedPreconditionSites$ > a.log 2>&1; a=$?; cat a.log
go test -count=1 ./cmd/cloudemu -run 'TestServeWireErrors/azure/error/(if-match-412|subnet-in-use|tag-name-in-use)'; b=$?
go test -count=1 ./server/wire/azurearm -run TestFailedPreconditionSitesGolden; c=$?
go test -count=1 ./providers/azure/dns ./providers/azure/apimanagement ./providers/azure/tablestorage ./providers/azure/cosmosdb ./providers/azure/virtualmachines ./providers/azure/vnet; d=$?
echo "exit codes on the old code: $a $b $c $d"
grep -q "status 409.*PreconditionFailed" a.log && [ $a -ne 0 ] && [ $b -ne 0 ] && [ $c -ne 0 ] && [ $d -ne 0 ]
