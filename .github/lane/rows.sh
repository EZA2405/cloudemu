go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m ./cmd/cloudemu -run 'TestStopWithOpenRequests|TestServeLiveTail|TestServeWorkers|TestPersist|TestSecondServer|TestStateFileChanged|TestLongRequests|TestKubectlExec|TestUnchangedBodies|TestMetadataOnly|TestResetLeaves|TestGuard'
