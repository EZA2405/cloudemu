go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 25m -run 'TestStateRoundTrip|TestGoldenState' ./cmd/cloudemu
go test -count=1 -timeout 20m ./persist
