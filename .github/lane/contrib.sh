cd contrib/realengine && go vet ./blobstore && go test -count=1 ./blobstore
cd contrib/server && go vet . && go test -count=1 -run "TestEngineBodiesSurviveCrashAfterOverwrite|TestBundleFromEngineServerRestoresWithoutEngine|TestSnapshotResetRestoreWithEngine|TestPinnedReferenceSurvivesResetAndRestore|TestStorageRefsDoNotCollideAcrossClouds|TestFailedRestoreKeepsEngineData" .
go test -race -count=1 ./services/storage/storageengine
