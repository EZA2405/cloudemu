go build -o /tmp/cloudemu ./cmd/cloudemu
sync
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m ./cmd/cloudemu -run 'TestStopWithOpenRequests|TestServeLiveTail|TestServeWorkers|TestPersist|TestSecondServer|TestStateFileChanged|TestBundleAsStateFile|TestLongRequests|TestKubectlExec|TestUnchangedBodies|TestMetadataOnly|TestResetLeaves|TestServeExits'
