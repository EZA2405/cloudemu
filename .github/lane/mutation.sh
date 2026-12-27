sed -i 's/coll, item, mode, ifMatch(r))/coll, item, mode, "")/' server/azure/cosmosdb/document.go && ! git diff --quiet server/azure/cosmosdb/document.go
if go test -count=1 -run TestSDKCosmosUpsertIfMatch ./server/azure/cosmosdb > /tmp/m.log 2>&1; then false; else cat /tmp/m.log; grep -q 'stale If-Match' /tmp/m.log; fi
