go run ./internal/interceptgen
go test -count=1 ./internal/archguard
go test -count=1 -run 'TestUnlockEffects|TestDeliveryRunsAfterUnlock|TestEveryDriverCall' ./providers/... 2>&1 | grep -v "no test" | grep -v "^ok"; true
go test -count=1 -run TestUnlockEffectsSDK ./server/aws/dynamodb ./server/aws/s3 ./server/azure/... ./server/gcp/... 2>&1 | grep -v "no test" | grep -v "^ok"; true
