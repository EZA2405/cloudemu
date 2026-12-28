go test -count=40 -timeout 30m -v ./server/serverkit -run 'TestStopEndsWaitingRequests/stalled-upload'
