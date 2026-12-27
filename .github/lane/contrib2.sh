docker build -t cloudemu:ci .
(cd contrib/testcontainers && go build ./... && go vet ./... && CLOUDEMU_TEST_IMAGE=cloudemu:ci go test -count=1 ./...)
(cd contrib/dockerengine && go build ./... && go vet ./... && go test -count=1 -timeout 40m ./...)
