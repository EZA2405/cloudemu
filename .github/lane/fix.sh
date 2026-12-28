set +e; bad=0; T=$(git rev-parse HEAD)
P="./seed ./server/oci ./server/oci/monitoring ./providers/oci/identity ./providers/gcp ./providers/gcp/gcs ./providers/gcp/firestore ./providers/gcp/monitoring ./providers/gcp/cloudfunctions ./providers/gcp/servicenetworking"
go build ./... || bad=1; go vet $P || bad=1
go test -count=1 $P ./internal/archguard ./internal/coveragegen ./providers ./cmd/cloudemu -run '^(TestP|TestO|TestC|TestG|TestR|TestS[a-r]|TestM|TestW)' -skip 'TestCLI|TestStart' 2>&1 | grep -v '^ok' | cut -c1-400; [ ${PIPESTATUS[0]} = 0 ] || bad=1
golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./internal/... ./cmd/cloudemu ./providers/gcp/... ./providers/oci/... ./server/oci/... ./server/gcp/... ./server/wire/... ./seed/... || bad=1
echo "--- without the fixes (must fail)"
git checkout -q $(git merge-base HEAD origin/arch/pr3) 2>/dev/null; git checkout -q $T~3 -- providers seed server; git checkout -q $T -- providers/gcp/project_purge_test.go seed/oci_users_test.go server/oci/containers_test.go
go test -count=1 ./providers/gcp ./seed ./server/oci -run 'TestPurge|KeyAddedLater|CompartmentMustExist' 2>&1 | grep -- '--- FAIL\|^ok\|^FAIL' | cut -c1-160
echo "end bad=$bad"; exit $bad
