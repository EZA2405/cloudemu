go test -count=1 ./internal/memstore ./providers/oci/vcn ./server/oci/...
go test -count=1 -run 'Versioned|SnapshotCoverage' -v ./internal/archguard
go test -count=1 -v -run 'TestSave|TestFreeze|TestGuardVersioned|TestGenerationMisses' ./persist
go test -count=1 -run 'TestGenerationChangesOnEveryWrite' ./providers/aws ./providers/azure ./providers/gcp ./providers/oci
