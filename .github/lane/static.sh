go test -count=1 ./internal/archguard/...
go generate ./...
go run ./internal/compatgen
git status --short --branch | head
git diff --stat | tail -3
go build -o /tmp/cloudemu ./cmd/cloudemu
sed -i -E "s/, servetest\.Fault\{/, \&servetest.Fault{/; s/Inject\(ctx, fault\)/Inject(ctx, \&fault)/" cmd/cloudemu/*_test.go
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "TestServeScope/azure/scope" ./cmd/cloudemu
