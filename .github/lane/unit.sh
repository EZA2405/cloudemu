go test -count=1 ./server ./server/aws/... ./server/wire/... ./server/serverkit ./internal/servetest .
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
