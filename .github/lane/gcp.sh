go vet ./providers/gcp
go test -count=1 -v -run "TestProbe" ./providers/gcp
