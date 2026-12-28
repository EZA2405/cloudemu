git checkout -q 8aadf5b2c67d0c35f5994771265cfd961be3aca8 -- server/gcp/gcp.go server/gcp/gcs server/gcp/pubsub server/gcp/eventarc server/gcp/cloudfunctions server/gcp/monitoringpubsub.go providers/gcp/gcs providers/gcp/pubsub providers/gcp/eventarc providers/gcp/cloudfunctions providers/gcp/gcp.go services/eventbus && git show HEAD:server/gcp/gcs/event_calls_sdk_test.go > server/gcp/gcs/event_calls_sdk_test.go && rm -f providers/gcp/gcs/events.go providers/gcp/eventarc/transport.go providers/gcp/cloudfunctions/gcstrigger.go providers/gcp/cloudfunctions/pubsubtrigger.go
go test -count=1 -run 'TestLibraryObject' ./providers/gcp
go test -count=1 -run 'TestSDKUploadRecordsOnlyStorageCalls' ./server/gcp/gcs
go test -count=1 -run 'TestGuardServedWiring' ./server/gcp ./server/aws ./server/azure
