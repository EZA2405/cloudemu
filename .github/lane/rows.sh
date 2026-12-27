go vet ./cmd/cloudemu ./internal/servetest/runcheck
go test -count=1 ./internal/servetest/runcheck
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run 'TestPersistConsistency/P09|TestPersistRestartPolicy/P11|TestServeScale/J07|TestUnchangedBodiesNeverRewritten|TestMetadataOnlyKeepsSavedBodies|TestSecondServerRefusesStateInUse|TestStateFileChangedOnDiskIsNotOverwritten|TestBundleAsStateFileFailsWithInstructions|TestResetLeavesCarriedStateAlone'
