cd contrib/server && go vet . && go test -count=1 -run 'Engine|PinnedReference' .
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./internal/archguard
