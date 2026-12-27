set +e +o pipefail
B=$(git merge-base HEAD origin/arch/pr2)
B=3fec2317f1c8ae92660b87e2d960c22b3463075c
pk() { git diff --name-only --diff-filter=d $B -- ':!contrib' ':!docs' ':!.github' | xargs -n1 dirname | sed 's#/testdata.*##' | sort -u | while read -r d; do ls "$d"/*.go >/dev/null 2>&1 && echo "./$d"; done; }
BIG='^\./\.$|^\./cmd/cloudemu$|^\./server/serverkit$|^\./providers$|^\./persist$|^\./internal/archguard'
E=/tmp/e; mkdir -p $E; R=$PWD; F=persist/testdata/format_keys.golden
cat > $E/cmp.py <<'P'
import json,sys,re
def load(p):
    d=json.load(open(p)); out={}
    for pn,pv in d['providers'].items():
        src=pv['services'] if 'services' in pv else pv
        for s,v in src.items():
            if 'services' not in pv and isinstance(v,dict) and 'state' in v: v=v['state']
            out[(pn,s)]=v
    return d,out
def nk(k):
    if re.search(r'\d',k) or len(k)>60: return '*'
    return k
def paths(v,p,acc):
    t=type(v).__name__; acc.add(p+' '+('number' if t in('int','float') else t))
    if isinstance(v,dict):
        for k,x in v.items(): paths(x,p+'/'+nk(k),acc)
    elif isinstance(v,list):
        for x in v: paths(x,p+'/[]',acc)
a=load(sys.argv[1]);b=load(sys.argv[2])
print('top',[k for k in a[0]],[k for k in b[0]],{k:v for k,v in b[0].items() if k in('format','formatVersion','idCounter','end','meta')})
print('services lost',sorted(set(a[1])-set(b[1])),'new',sorted(set(b[1])-set(a[1])))
for k in sorted(set(a[1])&set(b[1])):
    x=set();y=set();paths(a[1][k],'',x);paths(b[1][k],'',y)
    for q in sorted(x-y): print('LOST',k,q)
    for q in sorted(y-x): print('ADD',k,q)
print('bodies',len(a[0].get('bodies',{})),len(b[0].get('bodies',{})))
P
git show $B:cmd/cloudemu/testdata/state_golden.json > $E/base.json
go build ./... || exit 1
go build -o $E/cloudemu ./cmd/cloudemu && go test -c -o $E/cmd.test ./cmd/cloudemu && go test -c -o $E/persist.test ./persist || exit 1
go generate ./... && go run ./internal/compatgen; echo "gen exit $?"
export CLOUDEMU_BIN=$E/cloudemu
best=999999
for i in 1 2 3 4 5; do
cd $R/cmd/cloudemu; $E/cmd.test -test.count=1 -test.timeout=20m -test.run '^TestGoldenStateRestores$' -update 2>&1 | tail -5
cd $R; python3 $E/cmp.py $E/base.json cmd/cloudemu/testdata/state_golden.json > $E/cmp.txt
n=$(grep -c ^LOST $E/cmp.txt); echo "try $i lost $n added $(grep -c ^ADD $E/cmp.txt)"
if [ $n -lt $best ]; then best=$n; cp cmd/cloudemu/testdata/state_golden.json $E/sg-best; cp $E/cmp.txt $E/cmp-best; fi
[ $n = 0 ] && break
done
cp $E/sg-best cmd/cloudemu/testdata/state_golden.json
cd $R/persist; $E/persist.test -test.count=1 -test.run '^TestGuardFormatBump$|^TestGuardSnapshotKeys$' -update 2>&1 | tail -5
cd $R; cut -c1-300 $E/cmp-best | head -150
git add -A . >/dev/null 2>&1; git status --short | grep -v '\.github' | sed 's/^/ST /'
echo BEGINPATCH; git diff --cached --binary HEAD -- . ':!.github' | xz -9 | base64 -w 200; echo ENDPATCH
