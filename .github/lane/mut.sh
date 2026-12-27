set -u
T="go test -count=1 ./providers/azure ./server/azure -run TestGuardAzureMembersRegistered|TestPurgedServicesStayMembers|TestResourceGroupDeleteCascadesEveryType"
$T || { echo "RED on the code itself"; exit 1; }
for m in Kusto Logic; do
  cp providers/azure/azure.go /tmp/a.go
  sed -i "/^\t\t{p\.$m\.Mock, extra/d" providers/azure/azure.go
  cmp -s providers/azure/azure.go /tmp/a.go && { echo "mutation $m did not apply"; exit 1; }
  $T > /tmp/m.log 2>&1 && { echo "mutation $m NOT caught"; exit 1; }
  echo "== without $m"; grep -E 'FAIL|_test.go' /tmp/m.log | head -12
  grep -q -- '--- FAIL: TestGuardAzureMembersRegistered' /tmp/m.log && grep -q -- '--- FAIL: TestResourceGroupDeleteCascadesEveryType' /tmp/m.log || { echo "a test missed $m"; exit 1; }
  cp /tmp/a.go providers/azure/azure.go
done
