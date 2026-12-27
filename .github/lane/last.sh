rc=0
go build ./... || exit 1
go vet ./... || rc=1
go generate ./... && go run ./internal/compatgen || rc=1
git diff --stat --exit-code -- . ":!.github" || { echo GENDIFF; rc=1; }
go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout=50m -run "^TestServeStateRoundTrip\$|^TestGoldenStateRestores\$|^TestGuard" ./cmd/cloudemu ./persist || rc=1
exit $rc
