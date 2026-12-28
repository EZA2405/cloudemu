go vet ./server/oci
go test ./server/oci -run TestRefusalsGolden -update-refusals
cat server/oci/testdata/refusals.golden
