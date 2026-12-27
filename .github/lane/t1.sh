go build ./...
go test -count=1 ./internal/memstore ./internal/snapshot/... ./internal/monitoring/... ./internal/itemindex
go test -count=1 -run 'Versioned|SnapshotCoverage' -v ./internal/archguard
go test -count=1 -v -run 'TestSave|TestFreeze|TestGuardVersioned|TestGenerationMisses' ./persist
go test -count=1 -run 'TestGenerationChangesOnEveryWrite' ./providers/aws ./providers/azure ./providers/gcp ./providers/oci
go test -count=1 -run 'TestGenerationMovesOnWireWrite' ./server/aws/sqs ./server/azure/keyvault ./server/gcp/secretmanager ./server/oci/objectstorage
go vet ./persist ./internal/archguard ./internal/memstore ./internal/snapshot/...
