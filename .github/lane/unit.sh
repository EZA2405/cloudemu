P="./internal/memstore ./internal/snapshot ./persist/... ./features/timetravel ./services/storage/... ./config ./providers/aws/s3 ./providers/azure/blobstorage ./providers/gcp/gcs ./providers/oci/objectstorage ./server/serverkit"
go vet $P ./internal/enginetest; a=$?
go test -count=1 $P; b=$?
echo "rc $a $b"; [ $a$b = 00 ]
