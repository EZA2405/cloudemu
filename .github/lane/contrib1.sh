(cd contrib/server && go build ./... && go vet ./... && go test -count=1 ./...)
(cd contrib/realengine && go build ./... && go vet ./... && go test -count=1 -timeout 30m ./...)
