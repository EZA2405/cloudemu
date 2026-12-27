CLOUDEMU_RATCHET_BASE=03d5dcd95ae22dadbd574bfe342d0d25615f6f54 go test -count=1 ./internal/archguard/... ./internal/servetest/
go test -count=1 ./persist -run TestGuard
go test -count=1 ./server/aws/apigateway ./server/aws ./server/azure/cosmosdb ./server/azure/functions ./server/azure/loadbalancer ./server/gcp/eventarc ./server/gcp/fcm ./server/gcp/firestore ./server/gcp/loadbalancer ./providers/azure/cosmosdb
go test -race -count=1 ./server/azure/cosmosdb ./providers/azure/cosmosdb
sed -i 's/coll, item, mode, ifMatch(r))/coll, item, mode, "")/' server/azure/cosmosdb/document.go && ! git diff --quiet server/azure/cosmosdb/document.go
go test -count=1 -run 'TestSDKCosmosUpsertIfMatch' ./server/azure/cosmosdb > /tmp/m.log 2>&1; rc=$?; cat /tmp/m.log; test $rc -ne 0 && grep -q 'stale If-Match' /tmp/m.log
