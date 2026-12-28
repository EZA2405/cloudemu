go test -count=1 ./internal/archguard/...
go test -count=1 ./persist -run TestGuard
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./internal/archguard/... -run TestGuard
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./persist -run TestGuard
go generate ./...
go run ./internal/compatgen
git diff --exit-code --stat -- docs providers server services internal
