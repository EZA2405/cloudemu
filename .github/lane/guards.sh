set +e; rc=0
CLOUDEMU_RATCHET_BASE=03d5dcd95ae22dadbd574bfe342d0d25615f6f54 go test -count=1 ./internal/archguard/... ./internal/servetest/... || rc=1
echo ==DEV; CLOUDEMU_RATCHET_BASE=$(git rev-parse origin/development) go test -count=1 -run TestGuardRatchetsOnlyShrink ./internal/archguard | cut -c1-330
go test -count=1 -run TestGuard ./persist ./providers ./cmd/cloudemu || rc=1
go generate ./... && go run ./internal/compatgen || rc=1
git diff --stat --exit-code -- . ':!.github' || { echo GENDIFF; rc=1; }
exit $rc
