go vet ./server/aws/eventbridge
golangci-lint run --timeout=9m --new-from-rev=origin/development ./server/aws/eventbridge/...
go test -count=1 ./server/aws/eventbridge
go test -race -count=60 -cpu 1,2,4 -run TestSDKAPIDestinationStopsWhenProviderCloses ./server/aws/eventbridge
go test -c -o /tmp/eb.test ./server/aws/eventbridge && (for i in 1 2 3 4 5 6 7 8; do (cd server/aws/eventbridge && /tmp/eb.test -test.count=60 -test.run TestSDKAPIDestinationStopsWhenProviderCloses) & done; r=0; for j in $(jobs -p); do wait $j || r=1; done; exit $r)
