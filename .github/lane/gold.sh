go test -count=1 ./server/azure -run 'TestRefusalsGolden' -update-refusals || true
echo "@@GOLD"; git ls-files -o -m --exclude-standard server/azure/testdata/refusals | grep golden | tar czf - -T - | base64 -w0; echo; echo "@@GOLDEND"
