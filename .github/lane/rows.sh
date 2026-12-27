set +e; rc=0
go build -o /tmp/cloudemu ./cmd/cloudemu || exit 1
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=50m -run '^TestServeStateRoundTrip$|^TestGoldenStateRestores$' ./cmd/cloudemu 2>&1 | grep -E '^ *--- FAIL|^ok|^FAIL|_test.go:|roundtrip.go' | cut -c1-300 | head -80; [ ${PIPESTATUS[0]} = 0 ] || rc=1
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=40m ./persist ./providers ./server/serverkit . 2>&1 | grep -E '^ *--- FAIL|^ok|^FAIL|_test.go:' | cut -c1-300 | head -80; [ ${PIPESTATUS[0]} = 0 ] || rc=1
exit $rc
