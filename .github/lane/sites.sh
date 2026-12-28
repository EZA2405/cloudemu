go test -count=1 -v -run 'TestZZList' ./internal/archguard | grep 'SITE server/aws'
go test -count=1 ./internal/archguard ./persist -run 'TestGuard'
