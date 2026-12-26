go build ./...
go generate ./...
go run ./internal/compatgen
git status --short | head
go test -race -count=1 ./internal/containers ./providers/azure ./providers/azure/resourcegroups ./server/azure/resourcegroups
go test -count=1 -run "TestAzure" .
go test -count=1 ./persist -run TestGuard
go test -count=1 ./internal/archguard -run "TestGuardHandlersCallNoOtherService|TestGuardNoServiceCallUnderLock|TestGuardEveryDriverCallIsIntercepted|TestGuardDocsNameEveryGuard"
