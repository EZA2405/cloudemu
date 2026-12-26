set -x
git add -A >/dev/null 2>&1
go run ./internal/interceptgen
go run ./internal/clonegen
go run ./internal/coveragegen
go build ./...
go test -count=1 ./cmd/cloudemu -run 'TestGoldenState' -update 2>&1 | tail -20
go test -count=1 ./persist -run 'Golden|Format|SnapshotKeys' -update 2>&1 | tail -20
go test -count=1 ./cmd/cloudemu -run 'TestGoldenState' 2>&1 | tail -20
git add -N . ; git diff --stat | cat
echo "@@PATCH"
git diff --binary | gzip -9 | base64 -w 200
echo "@@END"
