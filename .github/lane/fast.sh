set +e; rc=0
go build ./... || exit 1
CLOUDEMU_RATCHET_BASE=468fd1fbe332ea8e61dc264599a7e5ee9b882342 go test -count=1 ./internal/archguard/... ./internal/servetest/runcheck || rc=1
go test -count=1 -run TestGuard ./persist ./providers ./cmd/cloudemu || rc=1
go test -count=1 ./providers/gcp/... ./server/gcp ./server/gcp/gcs ./server/gcp/vertexai ./server/azure ./server/serverkit ./persist/... ./internal/memstore ./internal/snapshot ./providers/aws/ecs ./providers/azure || rc=1
exit $rc
