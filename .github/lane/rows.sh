go test -count=1 -v -run "TestServeScope/azure/databricks|TestServeStateRoundTrip/.*/azure/databricks|TestGoldenStateRestores" ./cmd/cloudemu
bash -c "git stash -q -u; git checkout -q -f 883e20e79 && go test -count=1 -v -run TestServeScope/azure/databricks ./cmd/cloudemu"
