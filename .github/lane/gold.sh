go test -count=1 ./server/azure -run TestRefusalsGolden -update-refusals
tar czf - server/azure/testdata/refusals/*.golden | base64 -w 200 | sed 's/^/GOLD:/'
