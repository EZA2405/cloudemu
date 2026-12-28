set +e; set +o pipefail
go generate ./... >/tmp/gen.log 2>&1
go test -count=1 ./server/azure -run 'TestRefusalsGolden' 2>&1 | grep -v '^ *--- PASS' | cut -c1-600 | head -80
go test -count=1 ./server/azure/... 2>&1 | grep -v '^ok\|no test files\|^=== \|^ *--- PASS' | cut -c1-400 | head -120
true
