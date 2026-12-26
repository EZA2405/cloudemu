go vet ./cmd/cloudemu ./internal/archguard ./server/serverkit
go test -count=1 ./providers/kubernetes ./server/kubernetes
go test -count=1 -run "Intercept|GuardKnownIssue" ./internal/archguard
go test -count=1 -run "TestClusterTokenOnEveryCloudServer|TestSigV4DoesNotReach|TestAliasedPath" ./server
