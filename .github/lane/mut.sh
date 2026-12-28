git show 95f6f73ab:persist/state_dir.go > persist/state_dir.go
sed -i '/gate.OnOwnedDone(a.markDirty)/d; s/^\t\t\t\tdefer a.markDirty()$//' server/serverkit/serverkit.go
go vet ./persist ./server/serverkit
go test -count=1 ./persist -run 'TestStateDirFailedSavesLeaveNothing|TestStateDirAfterCrash' > /tmp/1 2>&1 && exit 1
go test -count=1 ./server/serverkit -run 'TestBackgroundWorkMakesSaveDue|TestFailedSeedMakesSaveDue' > /tmp/2 2>&1 && exit 1
grep -hE -- '--- FAIL' /tmp/1 /tmp/2
[ "$(grep -hE -- '^--- FAIL' /tmp/1 /tmp/2 | wc -l)" = 4 ]
