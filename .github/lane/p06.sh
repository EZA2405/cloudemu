go build -race -o /tmp/race.bin ./cmd/cloudemu
go build -o /tmp/plain.bin ./cmd/cloudemu
cat > /tmp/d.py <<'PY'
import json,sys,subprocess,time,urllib.request,os
def req(m,p,d=None,h={}):
    r=urllib.request.Request('http://127.0.0.1:%s%s'%(PORT,p),data=d,method=m,headers=h)
    try:
        with urllib.request.urlopen(r) as x: return x.status,x.read()
    except urllib.error.HTTPError as e: return e.code,e.read()
def auth(s): return {"Authorization":"AWS4-HMAC-SHA256 Credential=test/20261227/us-east-1/%s/aws4_request, SignedHeaders=host, Signature=00"%s}
def diff(a,b,p=''):
    if type(a)!=type(b): return [(p,str(a)[:80],str(b)[:80])]
    if isinstance(a,dict):
        o=[]
        for k in sorted(set(a)|set(b)):
            o+= diff(a[k],b[k],p+'/'+k) if k in a and k in b else [(p+'/'+k,str(a.get(k,'-'))[:160],str(b.get(k,'-'))[:160])]
        return o
    if isinstance(a,list):
        if len(a)!=len(b): return [(p,'len %d'%len(a),'len %d'%len(b))]
        return sum((diff(x,y,p+'/%d'%i) for i,(x,y) in enumerate(zip(a,b))),[])
    return [] if a==b else [(p,str(a)[:80],str(b)[:80])]
def export(): return json.loads(req('GET','/_cloudemu/snapshot')[1])
def show(n,a,b):
    for x in (a,b): x.pop('idCounter',None); x.pop('end',None); x.pop('bodies',None)
    d=diff(a['providers'],b['providers']); print('  ',n,len(d),'differences'); [print('      ',x) for x in d[:6]]
PORT=62950
for b,extra in [(b,x) for b in sys.argv[1:] for x in ([],['--tick-interval','0'])]:
    PORT+=1
    p=subprocess.Popen([b,'serve','--quiet','--providers','aws','--aws-port',str(PORT),'--k8s-port','']+extra,stdout=subprocess.DEVNULL,stderr=open(b+'.err','w'))
    try:
        for _ in range(100):
            try:
                if req('GET','/_cloudemu/health')[0]==200: break
            except Exception: time.sleep(.2)
        print(os.path.basename(b),extra)
        print('   put',req('PUT','/b1',None,auth('s3'))[0],req('PUT','/b1/k',b'body',auth('s3'))[0],
          req('POST','/',b'{"QueueName":"q"}',{**auth('sqs'),'Content-Type':'application/x-amz-json-1.0','X-Amz-Target':'AmazonSQS.CreateQueue'})[0])
        t=time.time(); e0=export(); print('   export took %.2f'%(time.time()-t))
        e1=export(); show('second export at once',json.loads(json.dumps(e0)),e1)
        for s in (1,2,4,8):
            time.sleep(s); show('%.1f s after the first, no restore'%(time.time()-t),json.loads(json.dumps(e0)),export())
        e2=export(); raw=req('GET','/_cloudemu/snapshot')[1]
        t=time.time(); c,m=req('POST','/_cloudemu/snapshot',raw[:len(raw)//2]); print('   bad restore',c,m[:120],'%.2f s'%(time.time()-t))
        show('after a refused restore',e2,export())
    finally:
        p.terminate(); p.wait()
    print('   race reports:',open(b+'.err').read().count('DATA RACE'))
PY
python3 /tmp/d.py /tmp/plain.bin /tmp/race.bin
