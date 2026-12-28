git config user.email t@t; git config user.name t
base=$(git rev-parse HEAD)
bad=0
for m in providers/oci/objectstorage:PutObject providers/gcp/pubsub:SendMessage; do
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
  CLOUDEMU_SERVE=guards go test -count=1 -vet=off -ldflags=-w $tests > /tmp/o 2>&1 || true
  echo "RED for $m: $(grep '^FAIL.*cloudemu' /tmp/o | awk '{print $2}' | sed 's|.*/v2/||' | tr '\n' ' ') planted=$(grep -c 'planted' /tmp/o)"
  git reset -q --hard $base; rm -f /tmp/sel
done
exit $bad
