go test -count=1 ./providers/azure/eventgrid ./server/azure/eventgrid
go test -race -count=1 ./providers/azure/eventgrid ./server/azure/eventgrid
go test -count=1 ./internal/archguard/...
go test -count=1 ./persist
