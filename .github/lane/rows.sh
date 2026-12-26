go test -count=1 ./cmd/cloudemu -run "TestServeContainers/gcp/|TestServeStateRoundTrip//gcp/|TestCLI/CL5|TestCLIRestart|TestGoldenStateRestores|TestPersistRestorePolicy|TestSameBody|TestServeWireErrors/gcp"
(cd contrib/terraform && TF_LEG=gcp go test -count=1 -timeout 25m -run TestTerraformLifecycle .)
