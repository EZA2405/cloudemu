git show HEAD~1:server/gcp/gcs/resumable_upload.go > server/gcp/gcs/resumable_upload.go && ! go test -count=1 -run TestResumableUploadOpenRange ./server/gcp/gcs/
