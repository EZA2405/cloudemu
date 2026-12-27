go test -count=1 ./internal/archguard
go test -count=1 ./persist -run TestGuard
go run ./internal/compatgen
