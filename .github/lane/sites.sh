sed -i "/server.aws/d" internal/archguard/testdata/handler_rules.txt
go test ./internal/archguard -run TestGuardHandlersWriteNoRules
