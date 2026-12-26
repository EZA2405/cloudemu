go generate ./...
git diff --exit-code --stat
go run ./internal/compatgen
git diff --exit-code --stat
CLOUDEMU_RATCHET_BASE=29d6db4bcbe7e95416f7614234a681568a2a760a go test -count=1 ./internal/archguard
go test -count=1 -run 'TestGuard|TestGoldenState' ./persist ./providers ./cmd/cloudemu
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=60m -run 'TestServeStateRoundTrip' ./cmd/cloudemu
CLOUDEMU_RATCHET_BASE=29d6db4bcbe7e95416f7614234a681568a2a760aorigin/development go test -count=1 ./internal/archguard
