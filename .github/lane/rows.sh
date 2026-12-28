go build -o /tmp/cloudemu ./cmd/cloudemu
CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -timeout 20m -run "TestServeStateRoundTrip|OpenShift|HTPasswd|EnforceAuth" ./cmd/cloudemu
(cd contrib/terraform && go test -count=1 -timeout 20m -run "TestTerraformLifecycle/basic" .)
git checkout origin/arch/pr3 -- providers/azure/blobstorage/accounts.go providers/azure/blobstorage/blob_extensions.go providers/azure/blobstorage/blobstorage.go providers/azure/blobstorage/softdelete.go
go vet ./providers/azure/blobstorage && ! go test -count=1 -run "TestSnapshotDuringOverwrite" ./providers/azure/blobstorage
go vet ./providers/azure/blobstorage && ! go test -count=1 -run "TestCopyDuringOverwrite" ./providers/azure/blobstorage
go vet ./providers/azure/blobstorage && ! go test -count=1 -run "TestConcurrentOverwritesLeaveNoBytes" ./providers/azure/blobstorage
git checkout origin/arch/pr3 -- providers/gcp/vpc/firewall_policies.go
go vet ./providers/gcp/vpc && ! go test -count=1 -run "TestPolicyNetworkContext" ./providers/gcp/vpc
git checkout origin/arch/pr3 -- features/topology/packet_rules.go
go vet ./features/topology && ! go test -count=1 -run "TestCanConnectFollowsLayers" ./features/topology
git checkout origin/arch/pr3 -- server/azure/api_versions.go
go vet ./server/azure && ! go test -count=1 -run "TestTypeOfPath" ./server/azure
go vet ./server/azure && ! go test -count=1 -run "TestMoveResourcesReScopesStorageAccount" ./server/azure
git checkout origin/arch/pr3 -- providers/aws/sfn/integrations.go providers/aws/sfn/executions.go
go vet ./providers/aws && ! go test -count=1 -run "Effects" ./providers/aws
go vet ./server/aws/sfn && ! go test -count=1 -run "Effects" ./server/aws/sfn
git checkout origin/arch/pr3 -- server/aws/ecr/dataplane.go
go vet ./server/aws/ecr && ! go test -count=1 -run "Referrers|Authoriz" ./server/aws/ecr
