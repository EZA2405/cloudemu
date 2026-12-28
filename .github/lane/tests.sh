go vet . ./internal/librarytest
go test -count=1 -v -timeout 25m ./internal/librarytest
go test -count=1 .
