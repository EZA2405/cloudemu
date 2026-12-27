B=0cfba0adc31f11e1cc783ac988a42017c0c61df0
pk=$(git diff --name-only $B HEAD -- '*.go' | grep -v testdata | grep -v '^contrib/' | xargs -n1 dirname | sort -u | sed 's#^#./#')
echo $pk
test -z "$(gofmt -l $pk)"
golangci-lint run --timeout=20m --new-from-rev=$B $pk
