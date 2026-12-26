go test -count=1 ./server/azure/... ./server/wire/... ./server/serveflags ./server/serverkit ./providers/azure/... ./seed ./config ./internal/sdkconfig ./internal/coveragegen ./internal/containers ./persist ./server .
go test -count=1 ./internal/archguard/... ./internal/servetest/... ./persist -run TestGuard
go run ./internal/compatgen
git diff --exit-code -- docs/compat
