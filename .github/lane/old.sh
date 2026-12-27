# The gcloud rows against the binary of the base: they must fail there.
git worktree add -q --detach /tmp/base 66ee04337
(cd /tmp/base && go build -buildvcs=false -o /tmp/cloudemu-base ./cmd/cloudemu)
CLOUDEMU_BIN=/tmp/cloudemu-base go test -count=1 -v ./cmd/cloudemu -run '^TestCLIRestart$/^gcloud-(services|gke-cluster|run-deploy)$' > /tmp/old.log 2>&1 && { echo "rows pass on the old code"; exit 1; }
grep -E '^ *--- |ERROR|501' /tmp/old.log | cut -c1-400
[ "$(grep -cE '^ +--- FAIL: TestCLIRestart/gcloud-' /tmp/old.log)" = 3 ]
