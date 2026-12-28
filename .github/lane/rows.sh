set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
for leg in aws azure gcp; do
 echo "leg $leg"
 CLOUDEMU_LEG=$leg CLOUDEMU_HEAVY=1 CLOUDEMU_BIN=/tmp/cloudemu go test -count=1 -run 'TestPersistRestartPolicy|TestServeStateRoundTrip' ./cmd/cloudemu
done
