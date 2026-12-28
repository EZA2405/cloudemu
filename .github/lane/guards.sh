go build ./...
go test -count=1 ./internal/archguard/... ./internal/servetest
go test -count=1 ./persist -run TestGuard
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 -run "^TestGuardDeferralsOwnerApproved$" ./internal/archguard
