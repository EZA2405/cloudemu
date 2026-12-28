go test -count=1 ./internal/archguard/... ./persist -run TestGuard
go test -count=1 ./server/wire/... ./providers/azure
