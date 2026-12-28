go vet ./internal/ciselect
go test -count=1 ./internal/ciselect
golangci-lint run --timeout=20m ./internal/ciselect/...
for c in $(git log --format=%h -30 origin/development); do echo "== $(git log -1 --format='%h %s' $c | cut -c1-90)"; go run ./internal/ciselect -base $c~1 -head $c 2>&1 | grep -v "^$\|^Nothing" ; done
