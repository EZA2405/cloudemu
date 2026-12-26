go test -count=1 -timeout=40m ./persist/... ./server ./server/serverkit/... ./cmd/... ./features/... ./providers ./providers/operations
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=40m -run '^(TestCLI|TestCLIRestart)$' ./cmd/cloudemu
