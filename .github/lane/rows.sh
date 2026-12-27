go test -count=1 -v -run "TestServeScope/azure/databricks|TestServeStateRoundTrip/.*/azure/databricks|TestGoldenStateRestores" ./cmd/cloudemu
bash -c "git stash -q -u; git checkout -q -f 00795fe8b && go test -count=1 -v -run TestServeScope/azure/databricks ./cmd/cloudemu"
bash -c "git checkout -q -f 3b271535b && go test -count=1 -v -run TestServeScope/azure/databricks ./cmd/cloudemu"
