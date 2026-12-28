set +e; set +o pipefail
F='^--- FAIL|^    --- FAIL|^FAIL|_test.go:[0-9]+:|panic:|DATA RACE'
go test -count=1 -timeout 30m ./cmd/... >/tmp/c.log 2>&1; echo "cmd rc $?"; grep -aE "$F" /tmp/c.log | cut -c1-400 | head -40
go test -race -count=1 ./providers/azure/... ./server/azure/vnet ./server/azure/virtualmachines ./server/azure/disks ./services/networking/... ./services/compute/... >/tmp/r.log 2>&1; echo "race rc $?"; grep -aE "$F" /tmp/r.log | cut -c1-400 | head -40
cd contrib/terraform && go test -count=1 -timeout 40m -run "TestTerraformLifecycle/azure" . >/tmp/tf.log 2>&1; echo "tf rc $?"; grep -aE "$F|Error:|^ok" /tmp/tf.log | cut -c1-400 | tail -40
true
