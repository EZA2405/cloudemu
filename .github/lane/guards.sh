go test -count=1 ./internal/archguard/... ./internal/servetest/... ./internal/interceptgen
go test -count=1 ./persist -run TestGuard
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 ./internal/archguard -run "OnlyGrow|OnlyShrink|OnlyRise|TestBaseRules|TestMergeBase"
