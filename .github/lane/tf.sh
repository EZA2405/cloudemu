go build -o /tmp/cloudemu ./cmd/cloudemu
TF_LEG=azure CLOUDEMU_BIN=/tmp/cloudemu go -C contrib/terraform test -count=1 -timeout 30m -run "TestTerraformLifecycle/azure-(core|synapse|eventgrid|servicebus)" .
