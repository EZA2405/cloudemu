git worktree add -q /tmp/base 6a1b91617
P="./server/azure/acr ./server/azure/ai ./server/azure/aks ./server/azure/apimanagement ./server/azure/aro ./server/azure/batch ./server/azure/cache ./server/azure/containerapps ./server/azure/cosmosaccount ./server/azure/healthcareapis ./server/azure/iothub ./server/azure/keyvault ./server/azure/logic ./server/azure/monitor ./server/azure/notificationhubs ./server/azure/privatedns ./server/azure/recoveryservices ./server/azure/redisenterprise ./server/azure/search ./server/azure/servicebus ./server/azure/storageaccount ./server/azure/streamanalytics ./server/azure/virtualmachines ./server/azure/vnet "
flt() { grep -E '^(ok|FAIL|---|  +[-+l])' $1 | sed 's/[0-9.(]*s[)]*$//'; }
(cd /tmp/base && go test -p 4 -count=1 -run TestErrorsGolden $P > /tmp/b.log 2>&1) && echo "BASE GREEN"
go test -p 4 -count=1 -run TestErrorsGolden $P > /tmp/h.log 2>&1 || true
flt /tmp/b.log > /tmp/b.f; flt /tmp/h.log > /tmp/h.f
grep -c '^FAIL.*cloudemu' /tmp/b.f
diff /tmp/b.f /tmp/h.f && echo "SAME AS BASE"
