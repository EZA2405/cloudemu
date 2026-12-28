docker build -q -t cloudemu:ci .
export CLOUDEMU_IMAGE=cloudemu:ci CLOUDEMU_REQUIRE_TOOLS=docker
go test -count=1 -timeout 40m ./cmd/cloudemu -run 'TestServeWireErrors/|TestServeInject/'
