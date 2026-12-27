go test -count=1 ./internal/archguard/... || true
go generate ./...
go run ./internal/compatgen
test -z "$(git status --porcelain | tee /dev/stderr)"
go build -o /tmp/cloudemu ./cmd/cloudemu
sed -i -E "s/, servetest\.Fault\{/, \&servetest.Fault{/; s/Inject\(ctx, fault\)/Inject(ctx, \&fault)/" cmd/cloudemu/*_test.go
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -v -run "TestServeScope/azure/scope|TestCLI/CL4" ./cmd/cloudemu
