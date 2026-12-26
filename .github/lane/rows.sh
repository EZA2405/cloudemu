go test -count=1 ./cmd/cloudemu -run "TestServeContainers|TestPersistRestorePolicy|TestDataPlane|TestSameBody|TestServeStateRoundTrip//gcp/|TestGuard|TestGolden"
