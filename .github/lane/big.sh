set +e; rc=0
go test -count=1 -timeout=45m . ./server/serverkit ./providers ./persist/... ./internal/... || rc=1
go generate ./... && go run ./internal/compatgen || rc=1
git diff --stat --exit-code -- . ":!.github" || { echo GENDIFF; rc=1; }
exit $rc
