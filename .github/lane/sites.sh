go test -count=1 -v -run 'TestZZList|TestGuardHandlersWriteNoRules' ./internal/archguard | grep -E 'server/aws|FAIL|sites'
