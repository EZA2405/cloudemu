docker build -t cloudemu:lane .
CLOUDEMU_IMAGE=cloudemu:lane go test -count=1 -v ./cmd/cloudemu -run 'TestSingleFileBindMountRefused|TestPersistRestartPolicy/P11'
