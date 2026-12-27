go build -o /tmp/cloudemu ./cmd/cloudemu
sed -i "s/Inject(ctx, servetest.Fault{/Inject(ctx, \&servetest.Fault{/; s/Inject(ctx, fault)/Inject(ctx, \&fault)/" cmd/cloudemu/*_test.go
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 ./cmd/cloudemu -run "TestServeScope/azure/|TestServeStateRoundTrip//azure/|TestGoldenStateRestores|TestServeContainers/azure" -timeout 30m
go test -race -count=1 ./providers/azure ./providers/azure/subscriptions ./providers/azure/resourcegroups ./server/azure ./server/azure/subscriptions ./server/azure/resourcegroups ./seed
