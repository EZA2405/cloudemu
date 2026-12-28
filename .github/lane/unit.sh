go test -count=1 ./internal/archguard/... ./internal/servetest
go test -count=1 ./persist -run TestGuard
go test -count=1 -run "RowsRunInEvery|StateRowsCoverSnapshotKeysCatches" ./cmd/cloudemu
test -z "$(gofmt -l internal/archguard internal/servetest cmd/cloudemu contrib/terraform)"
