go test -count=1 ./internal/compatgen/ && go test -count=1 -run TestUnknownProviderNotImplemented -v ./server/azure/
