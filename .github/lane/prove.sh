set -x
base=$(git merge-base HEAD origin/arch/pr2)
git checkout "$base" -- server/oci/oci.go server/oci/{compute,logging,nosql,notifications,objectstorage,vault,vcn}/handler.go server/wire/ocirest/ocirest.go server/gcp/audit.go server/gcp/vpc server/azure/cosmosdb/armcommon.go server/aws/apigatewayv2/dataplane.go
for p in ./server/oci ./server/gcp ./server/azure/cosmosdb ./server/aws/apigatewayv2; do
  if go test -count=1 -run 'CompartmentLookup|RequestTakesOneToken|RouterAndRouteLookups|TestThroughput(Takes|Keeps)|TestInvocation' "$p" > out.txt 2>&1; then echo "UNEXPECTED PASS $p"; exit 1; fi
  grep -E -- '--- FAIL|_test.go:|build failed|got|want' out.txt | head -40
done
