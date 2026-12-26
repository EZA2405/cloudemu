go test -count=1 ./services/scope ./server ./server/azure ./server/azure/databricks/... ./server/azure/kusto ./server/azure/queue ./server/azure/tablestorage ./server/azure/blobstorage
go test -count=1 ./internal/archguard/... ./persist -run "TestGuard|DataPlane|Fixtures"
CLOUDEMU_RATCHET_BASE=3341a4211 go test -count=1 ./internal/archguard -run TestGuardRatchetsOnlyShrink
go test -count=1 ./server/wire/azurearm
