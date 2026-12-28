go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run "TestServeStateRoundTrip//k8s|TestGuardRowsRunInEveryMode|TestRowsRunInEveryModeCatches|TestGuardStateRowsCoverSnapshotKeys/other" ./cmd/cloudemu
go test -race -count=1 -run "RowsRunInEveryMode" ./cmd/cloudemu
