go test -count=1 ./server ./server/aws/... ./server/serverkit ./internal/servetest .
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
go test -count=1 $(go list ./server/wire/... | grep -v -e server/wire$ -e azurearm$)
go test -count=1 ./server/wire ./server/wire/azurearm
