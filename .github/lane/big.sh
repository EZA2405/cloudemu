set +e; rc=0
go test -count=1 -timeout=45m . ./server/serverkit ./providers ./internal/sdkconfig ./server ./server/kubernetes ./internal/containers || rc=1
CLOUDEMU_RATCHET_BASE=74be9d442308aab830f7eb4f85d2ade11525988c go test -count=1 ./internal/archguard/... || rc=1
exit $rc
