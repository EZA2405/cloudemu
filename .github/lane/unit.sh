go test -count=1 ./internal/lifecycle ./internal/snapshot ./providers/aws/sfn/... ./server/aws/sfn
go test -count=1 -run 'TestNothingChangesWhilePaused|TestSnapshotIsOneInstant' ./server/serverkit
go test -count=1 ./internal/archguard
