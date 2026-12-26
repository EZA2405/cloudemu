go test -count=1 ./services/scope ./services/databricks/... ./providers/azure/databricks ./providers/azure ./server/azure/databricks/... ./server/azure ./server/azure/resourcegraph
go test -count=1 ./internal/archguard/... ./persist
CLOUDEMU_RATCHET_BASE=3341a4211 go test -count=1 ./internal/archguard -run TestGuardRatchetsOnlyShrink
go test -race -count=1 ./providers/azure/databricks ./services/scope
go test -race -count=1 -run "Workspace|DataPlane|Scope" ./server/azure ./server/azure/databricks
