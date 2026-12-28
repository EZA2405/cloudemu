go test -race -count=1 ./server/wire/gcprest
go test -count=1 -timeout 30m ./cmd/cloudemu
