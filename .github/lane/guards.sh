go run ./internal/platformcheck ./cmd/cloudemu linux/amd64 linux/arm64 darwin/amd64 darwin/arm64 windows/amd64 windows/arm64
go test -count=1 ./internal/platformcheck ./internal/servetest/runcheck ./internal/archguard
CLOUDEMU_RATCHET_BASE=origin/development go test -count=1 -run '^(TestGuardCompatCellsOnlyGrow|TestGuardDeferralsOwnerApproved|TestGuardGuardsOnlyGrow|TestGuardLintConfigOnlyGrows|TestGuardRatchetsOnlyShrink|TestGuardRowFloorsOnlyRise)$' ./internal/archguard
golangci-lint run --timeout=20m --new-from-rev=origin/development ./internal/platformcheck/... ./internal/servetest/... ./internal/archguard/...
