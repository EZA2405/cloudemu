cd contrib/server && go test -count=1 -run "Engine|Bundle|Pinned|Snapshot" . && cd ../realengine && go test -count=1 ./blobstore
