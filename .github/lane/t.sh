go vet ./server/azure/blobstorage ./server/azure/servicebus ./server/azure/sql ./server/gcp/gcs ./server/gcp/pubsub
go test -count=1 -run TestUnlockEffects ./providers/aws/cloudwatchlogs ./providers/gcp/gcs
go test -count=1 -timeout 60s -run TestUnlockEffectsSDK ./server/azure/blobstorage ./server/azure/servicebus ./server/azure/sql ./server/gcp/gcs ./server/gcp/pubsub
