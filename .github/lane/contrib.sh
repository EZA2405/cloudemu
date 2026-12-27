set -e
go mod tidy && git diff --exit-code go.mod go.sum
for d in realengine server dockerengine terraform testcontainers; do
  echo "== $d"; (cd contrib/$d && go mod tidy && git diff --exit-code go.mod go.sum && go build ./... && go vet ./...)
done
(cd contrib/realengine && go test -count=1 ./...)
(cd contrib/server && go test -count=1 ./...)
