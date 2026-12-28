go test -count=1 ./internal/platformcheck ./internal/archguard ./internal/servetest/runcheck
CLOUDEMU_SERVE=guards go test -count=1 -race ./internal/servetest
golangci-lint run --timeout=20m --new-from-rev=origin/development ./internal/platformcheck/... ./internal/archguard/... ./internal/servetest/...
go run github.com/rhysd/actionlint/cmd/actionlint@v1.7.7 -color=false .github/workflows/ci.yml .github/workflows/security.yml
