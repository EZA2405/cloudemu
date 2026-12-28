go test -count=1 ./server/serverkit ./server/wire ./server/serveflags ./server/kubernetes ./server/aws/sqs ./server/aws/sfn ./server/aws/cloudwatchlogs ./persist ./internal/atomicfile ./internal/snapshot ./internal/lifecycle ./internal/servetest/... ./providers/aws/sqs ./providers/aws/sfn
go test -count=1 ./internal/archguard/... ./persist -run TestGuard
CLOUDEMU_SERVE=guards go test -count=1 ./cmd/cloudemu -run 'TestGuard|TestServePersist'
cd contrib/server && go build ./... && go vet ./...
