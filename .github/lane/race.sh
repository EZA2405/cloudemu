go test -race -count=1 ./providers/gcp ./providers/gcp/resourcemanager ./server/gcp ./server/gcp/resourcemanager ./seed
go test -count=1 ./internal/archguard/...
go test -count=1 ./persist -run TestGuard
golangci-lint run --timeout=9m --new-from-rev=cdbe57e93 $(git diff --name-only cdbe57e93 -- "*.go" | grep -v ^contrib | xargs -n1 dirname | sort -u | sed "s#^#./#")
