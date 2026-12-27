go install golang.org/x/vuln/cmd/govulncheck@latest
for d in . contrib/realengine contrib/server; do echo "== $d"; (cd $d && "$(go env GOPATH)/bin/govulncheck" ./... || echo "findings in $d"); done
