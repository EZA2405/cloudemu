go build -o /tmp/cloudemu ./cmd/cloudemu
go test -count=1 -v ./server/aws -run TestInProcessRegionsAreIsolated
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v ./cmd/cloudemu -run "TestServeScope/aws/scope/forged-region|TestPersistRestorePolicy/aws-unknown-region-key"
