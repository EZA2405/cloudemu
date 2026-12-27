go test -count=1 ./internal/archguard/... ./internal/servetest/runcheck/...
go test -count=1 ./persist -run TestGuard
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 -run "TestGuardRatchetsOnlyShrink|TestGuardRowFloors" ./internal/archguard
test -z "$(gofmt -l server cmd/cloudemu)"
golangci-lint run --timeout=9m --new-from-rev=origin/arch/pr3 ./server/... ./cmd/cloudemu
