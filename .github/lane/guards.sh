go test -count=1 ./internal/archguard/...
go test -count=1 -run TestGuard ./persist ./cmd/cloudemu
go generate ./... && git status --short && git diff --exit-code
CLOUDEMU_RATCHET_BASE=origin/arch/pr3 go test -count=1 -run TestGuardRatchetsOnlyShrink ./internal/archguard
