golangci-lint run --timeout=20m ./internal/ciselect/... || exit 1
go test -count=1 ./internal/archguard ./internal/ciselect || exit 1
git config user.email t@t; git config user.name t
base=$(git rev-parse HEAD)
bad=0
for m in providers/aws/sqs:SendMessage providers/azure/blobstorage:PutObject providers/oci/objectstorage:PutObject internal/pagination:Paginate providers/gcp/pubsub:SendMessage; do
  pkg=${m%%:*}; fn=${m##*:}
  python3 - $pkg $fn <<'PY'
import sys,re,glob
pkg,fn=sys.argv[1:]
for f in sorted(glob.glob(pkg+'/*.go')):
    if f.endswith('_test.go'): continue
    s=open(f).read(); m=re.search(r'(?m)^func (\([^)]*\) )?'+fn+r'(\[[^\]]*\])?\(',s)
    if m:
        k=s.index('{\n',m.end())
        # skip a brace of the signature
        s=s[:k+2]+'\tif true {\n\t\tpanic("planted")\n\t}\n\n'+s[k+2:]; open(f,'w').write(s); print('mutated',f); break
else: sys.exit('no '+fn)
PY
  git commit -qam planted
  GITHUB_OUTPUT=/tmp/sel go run ./internal/ciselect -base $base -head HEAD | grep -v '^$'
  tests=$(grep '^tests=' /tmp/sel | tail -1 | cut -d= -f2)
  svc=${pkg##*/}; near=$(echo $tests | tr ' ' '\n' | grep -E "/$svc$" | tr '\n' ' ')
  go test -count=1 $near > /tmp/o 2>&1 && { echo "MISSED $m"; bad=1; } || echo "CAUGHT $m: $(grep -c '^FAIL.*cloudemu' /tmp/o) of selected [$near] red: $(grep -m1 -o 'planted' /tmp/o)"
  git reset -q --hard $base; rm -f /tmp/sel
done
exit $bad
