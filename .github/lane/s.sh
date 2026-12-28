go vet ./internal/ciselect ./internal/archguard
go test -count=1 ./internal/ciselect ./internal/archguard
(cd contrib/terraform && go test -count=1 -run 'TestGuard' ./...)
golangci-lint run --timeout=20m --new-from-rev=origin/development ./internal/ciselect/... ./internal/archguard/...
go run github.com/rhysd/actionlint/cmd/actionlint@v1.7.7 -color=false .github/workflows/ci.yml
