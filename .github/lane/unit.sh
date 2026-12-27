go vet ./persist/... ./internal/atomicfile ./internal/snapshot/... ./internal/memstore ./server/admin ./server/serveflags ./server/serverkit ./cmd/cloudemu ./internal/servetest/... ./providers/aws/ecr ./providers/aws/lambda ./providers/azure/functions ./providers/gcp/cloudfunctions
GOOS=windows go vet ./persist
go test -count=1 ./persist/... ./internal/atomicfile ./internal/snapshot/... ./internal/memstore ./server/admin ./server/serveflags ./providers/aws/ecr ./providers/aws/lambda ./providers/azure/functions ./providers/gcp/cloudfunctions
go test -count=1 ./server/serverkit
go test -race -count=1 -run 'TestCarriedStateRace|TestRestoreInstallDuringTrafficRace|TestFlusherResetRace' ./server/serverkit
go test -count=1 ./internal/archguard -run 'TestGuardNoWholeSnapshotBuffering|TestGuardClock|TestGuardRatchets|TestGuardStructure'
cd contrib/terraform && go vet .
