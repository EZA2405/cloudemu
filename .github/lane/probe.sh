set -e
SHA=${1:-}
python3 -m venv /tmp/v && /tmp/v/bin/pip -q install boto3 azure-mgmt-resource==23.1.1 azure-storage-blob azure-keyvault-secrets google-cloud-storage google-auth cryptography requests kubernetes 2>&1 | tail -1
git fetch -q origin development || true
git worktree add --detach /tmp/base ee7d7eb25 >/dev/null 2>&1
go build -o /tmp/ce-head ./cmd/cloudemu
(cd /tmp/base && go build -o /tmp/ce-base ./cmd/cloudemu)
cat > /tmp/p.py <<'EOP'
import sys,os,json,time,subprocess,base64,datetime,signal,copy,re,shutil
import requests,urllib3,boto3,botocore
from botocore.config import Config
from botocore.exceptions import ClientError
urllib3.disable_warnings()
for k in list(os.environ):
    if k.startswith(('AWS_','GOOGLE_','AZURE_')): os.environ.pop(k)
os.environ['HOME']='/tmp/h'; os.makedirs('/tmp/h',exist_ok=True)
TAG,BIN=sys.argv[1:3]
A='http://127.0.0.1:4566';Z='https://127.0.0.1:4568';G='http://127.0.0.1:4569';K='https://127.0.0.1:4570'
ADM={'Authorization':'Bearer devtoken'}
def out(id,*a): print(f"@@{TAG}|{id}|"+' '.join(str(x).replace('\n',' ')[:420] for x in a),flush=True)
P=None
def start(*f):
    global P
    P=subprocess.Popen([BIN,'serve','--quiet','--admin-token','devtoken']+list(f),stdout=open('/tmp/'+TAG+'.log','a'),stderr=subprocess.STDOUT)
    for i in range(100):
        try:
            if requests.get(A+'/_cloudemu/health',timeout=1).ok: return
        except Exception: pass
        if P.poll() is not None: out('start',f,'EXIT',P.returncode,open('/tmp/'+TAG+'.log').read()[-300:]); return
        time.sleep(.1)
def stop():
    P.send_signal(signal.SIGTERM); P.wait(30)
def T(id,fn,show=None):
    try:
        r=fn(); out(id,'OK',show(r) if show else '')
        return r
    except ClientError as e:
        m=e.response; out(id,'ERR',m['ResponseMetadata'].get('HTTPStatusCode'),type(e).__name__,m['Error'].get('Code'),m['Error'].get('Message'))
    except Exception as e: out(id,'EXC',type(e).__name__,e)
def c(svc,k='AKIAADMIN00000000001',s='adminsecret',t=None,r='us-east-1',**kw):
    cfg=dict(retries={'max_attempts':0,'mode':'standard'},s3={'addressing_style':'path'},parameter_validation=False); cfg.update(kw)
    return boto3.client(svc,endpoint_url=A,region_name=r,aws_access_key_id=k,aws_secret_access_key=s,aws_session_token=t,config=Config(**cfg))
def seed():
    r=requests.post(A+'/_cloudemu/seed',headers=ADM,json={"iamUsers":[{"name":"admin","accessKeys":[{"accessKeyId":"AKIAADMIN00000000001","secretAccessKey":"adminsecret"}]}]})
    if not r.ok: out('seed',r.status_code,r.text)
CALLS=[('ec2','describe_vpcs',{}),('iam','list_users',{}),('sts','get_caller_identity',{}),('sns','list_topics',{}),('sqs','list_queues',{}),('rds','describe_db_instances',{}),('cloudformation','list_stacks',{}),('autoscaling','describe_auto_scaling_groups',{}),('elbv2','describe_load_balancers',{}),('cloudwatch','list_metrics',{}),('dynamodb','list_tables',{}),('kms','list_keys',{}),('logs','describe_log_groups',{}),('ssm','describe_parameters',{}),('secretsmanager','list_secrets',{}),('stepfunctions','list_state_machines',{}),('kinesis','list_streams',{}),('ecr','describe_repositories',{}),('ecs','list_clusters',{}),('events','list_rules',{}),('cloudtrail','lookup_events',{}),('acm','list_certificates',{}),('s3','list_buckets',{}),('route53','list_hosted_zones',{}),('cloudfront','list_distributions',{}),('lambda','list_functions',{}),('eks','list_clusters',{}),('apigateway','get_rest_apis',{}),('efs','describe_file_systems',{}),('apigatewayv2','get_apis',{}),('bedrock','list_foundation_models',{}),('opensearch','list_domain_names',{})]
def matrix(name,**kw):
    for s,op,a in CALLS:
        T(f'aws/{name}/{s}',lambda:getattr(c(s,**kw),op)(**a))
def aws_auth():
    matrix('good'); matrix('wrongsecret',s='nope'); matrix('unknownkey',k='AKIAUNKNOWN000000001')
    iam=c('iam'); 
    acct=c('sts').get_caller_identity()['Account']
    trust=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":f"arn:aws:iam::{acct}:root"},"Action":"sts:AssumeRole"}]})
    iam.create_role(RoleName='r1',AssumeRolePolicyDocument=trust)
    iam.put_role_policy(RoleName='r1',PolicyName='p',PolicyDocument=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:*","dynamodb:*","ec2:DescribeVpcs","sts:*"],"Resource":"*"},{"Effect":"Deny","Action":["dynamodb:ListTables"],"Resource":"*"}]}))
    a=T('aws/assume',lambda:c('sts').assume_role(RoleArn=f'arn:aws:iam::{acct}:role/r1',RoleSessionName='sess1'),lambda r:r['AssumedRoleUser']['Arn'])['Credentials']
    R=dict(k=a['AccessKeyId'],s=a['SecretAccessKey'],t=a['SessionToken'])
    T('aws/role/identity',lambda:c('sts',**R).get_caller_identity()['Arn'],str)
    matrix('role',**R)
    matrix('tamperedtoken',**{**R,'t':a['SessionToken'][:-4]+'AAAA'}); matrix('notoken',**{**R,'t':None})
    T('aws/extra-token-on-akia',lambda:c('sts',t='junk').get_caller_identity())
    # user policies
    iam.create_user(UserName='bob'); k=iam.create_access_key(UserName='bob')['AccessKey']; B=dict(k=k['AccessKeyId'],s=k['SecretAccessKey'])
    c('s3').create_bucket(Bucket='gate-a'); c('s3').create_bucket(Bucket='gate-b'); c('s3').put_object(Bucket='gate-a',Key='x/1',Body=b'one'); c('s3').put_object(Bucket='gate-a',Key='secret/1',Body=b'two')
    iam.put_user_policy(UserName='bob',PolicyName='p',PolicyDocument=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":["s3:GetObject","s3:PutObject"],"Resource":"arn:aws:s3:::gate-a/*"},{"Effect":"Allow","Action":["sqs:*","ec2:Describe*","ssm:GetParameter"],"Resource":"*"},{"Effect":"Deny","Action":"s3:GetObject","Resource":"arn:aws:s3:::gate-a/secret/*"},{"Effect":"Deny","Action":["sqs:CreateQueue","ec2:DescribeVpcs"],"Resource":"*"}]}))
    s3=c('s3',**B)
    T('aws/pol/s3-allow',lambda:s3.get_object(Bucket='gate-a',Key='x/1')['Body'].read(),str)
    T('aws/pol/s3-explicit',lambda:s3.get_object(Bucket='gate-a',Key='secret/1'))
    T('aws/pol/s3-implicit',lambda:s3.delete_object(Bucket='gate-a',Key='x/1')); T('aws/pol/s3-implicit-b',lambda:s3.get_object(Bucket='gate-b',Key='x/1')); T('aws/pol/s3-head',lambda:s3.head_object(Bucket='gate-a',Key='secret/1'))
    matrix('bob',**B)
    T('aws/pol/sqs-explicit',lambda:c('sqs',**B).create_queue(QueueName='q')); T('aws/pol/ec2-subnets',lambda:c('ec2',**B).describe_subnets())
    T('aws/pol/sts-always',lambda:c('sts',**B).get_caller_identity()['Arn'],str)
    T('aws/pol/assume-same-acct-root-trust-no-perm',lambda:c('sts',**B).assume_role(RoleArn=f'arn:aws:iam::{acct}:role/r1',RoleSessionName='bobs'))
    # session policy
    sp=c('sts').assume_role(RoleArn=f'arn:aws:iam::{acct}:role/r1',RoleSessionName='sp',Policy=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"s3:GetObject","Resource":"*"}]}))['Credentials']
    SP=dict(k=sp['AccessKeyId'],s=sp['SecretAccessKey'],t=sp['SessionToken'])
    T('aws/sesspol/s3get',lambda:c('s3',**SP).get_object(Bucket='gate-a',Key='x/1')['Body'].read(),str); T('aws/sesspol/s3put',lambda:c('s3',**SP).put_object(Bucket='gate-a',Key='x/2',Body=b'')); 
    # presigned
    def pre(id,cl,exp=60,mut=None,m='get_object',key='x/1',meth='GET',data=None):
        def f():
            u=cl.generate_presigned_url(m,Params={'Bucket':'gate-a','Key':key},ExpiresIn=exp)
            if mut:u=mut(u)
            if exp==1:time.sleep(2.5)
            r=requests.request(meth,u,data=data); return f'{r.status_code} {r.text[:260]}'
        T('aws/presign/'+id,f,str)
    v4=dict(signature_version='s3v4'); ad=c('s3',**v4)
    pre('good',ad); pre('put',ad,m='put_object',key='pp',meth='PUT',data=b'hey'); pre('wrongsecret',c('s3',s='nope',**v4)); pre('unknown',c('s3',k='AKIAUNKNOWN000000001',**v4)); pre('expired',ad,exp=1); pre('tampered',ad,mut=lambda u:u.replace('x/1','x/2')); pre('deny',c('s3',**B,**v4),key='secret/1'); pre('role',c('s3',**R,**v4)); pre('role-token-tampered',c('s3',**R,**v4),mut=lambda u:re.sub(r'(Security-Token=[^&]{5})[^&]{4}',r'\1ABCD',u)); pre('8days',ad,exp=8*86400); pre('wrongmethod',ad,meth='DELETE'); pre('unknown-region',c('s3',r='us-nowhere-9',**v4)); pre('sigv2',c('s3',signature_version='s3')); pre('sigv2-wrong',c('s3',s='nope',signature_version='s3'))
    r=requests.get(A+'/gate-a/x/1'); out('aws/anon/s3',r.status_code,r.text)
    pp=c('s3',**v4).generate_presigned_post('gate-a','form/1',ExpiresIn=60); r=requests.post(pp['url'],data=pp['fields'],files={'file':b'z'}); out('aws/presign/post',r.status_code,r.text)
    pp=c('s3',s='nope',**v4).generate_presigned_post('gate-a','form/2',ExpiresIn=60); r=requests.post(pp['url'],data=pp['fields'],files={'file':b'z'}); out('aws/presign/post-wrong',r.status_code,r.text)
    u=c('sts').generate_presigned_url('get_caller_identity'); r=requests.get(u); out('aws/presign/sts',r.status_code,r.text)
    T('aws/s3/head-bucket-wrongsecret',lambda:c('s3',s='nope').head_bucket(Bucket='gate-a'))
    # inactive key
    iam.update_access_key(UserName='bob',AccessKeyId=k['AccessKeyId'],Status='Inactive'); T('aws/inactive/iam',lambda:c('sts',**B).get_caller_identity()); T('aws/inactive/s3',lambda:c('s3',**B).list_buckets()); T('aws/inactive/ddb',lambda:c('dynamodb',**B).list_tables())
    # expire the sessions through the snapshot
    sn=requests.get(A+'/_cloudemu/snapshot',headers=ADM)
    n=[0]
    def walk(o):
        if isinstance(o,dict):
            for kk,v in o.items():
                if 'expir' in kk.lower() and isinstance(v,str) and v[:2]=='20': o[kk]='2020-01-01T00:00:00Z'; n[0]+=1
                else: walk(v)
        elif isinstance(o,list): [walk(v) for v in o]
    try:
        j=sn.json(); keys=[x for x in j.get('services',j) if 'sts' in x]; walk(j['services']['aws/sts'] if 'services' in j else j); r=requests.post(A+'/_cloudemu/snapshot',headers=ADM,json=j); out('expire',sn.status_code,keys,n[0],r.status_code,r.text)
    except Exception as e: out('expire','EXC',e,sn.text[:200])
    matrix('expired',**R); pre('expired-session',c('s3',**R,**v4))
    # unknown region / endpoints
    for s,op,a in [('ec2','describe_vpcs',{}),('s3','list_buckets',{}),('dynamodb','list_tables',{}),('lambda','list_functions',{}),('sqs','list_queues',{}),('sts','get_caller_identity',{})]: T(f'aws/badregion/{s}',lambda:getattr(c(s,r='us-nowhere-9'),op)(**a))
    T('ct/refused',lambda:c('cloudtrail').lookup_events(MaxResults=50))
    ev=c('cloudtrail').get_paginator('lookup_events').paginate().build_full_result()['Events']; out('ct/count',len(ev))
    seen=set()
    for e in ev:
        d=json.loads(e['CloudTrailEvent']); ui=d.get('userIdentity',{}); kk=(d['eventName'],d.get('errorCode'),ui.get('type'),ui.get('userName'))
        if d.get('errorCode') or ui.get('type')=='AssumedRole' or 'bob' in str(ui):
            if kk in seen or len(seen)>24: continue
            seen.add(kk); out('ct/ev',d['eventName'],d.get('eventSource'),d.get('errorCode'),(d.get('errorMessage') or '')[:90],json.dumps(ui)[:260])
    e=[json.loads(x['CloudTrailEvent']) for x in ev if x['EventName']=='CreateRole'][:1]; out('ct/full',json.dumps(e)[:420]); out('ct/user',[ (x['EventName'],x.get('Username'),x.get('AccessKeyId'),x.get('ReadOnly')) for x in ev[:4]])
def eks_token(name,region='us-east-1',k='AKIAADMIN00000000001',s='adminsecret',t=None,exp=60):
    from botocore.signers import RequestSigner
    sess=boto3.session.Session(k,s,t,region); cl=c('sts',k,s,t,region)
    rs=RequestSigner(cl.meta.service_model.service_id,region,'sts','v4',sess.get_credentials(),sess.events)
    u=rs.generate_presigned_url({'method':'GET','url':f'https://sts.{region}.amazonaws.com/?Action=GetCallerIdentity&Version=2011-06-15','body':{},'headers':{'x-k8s-aws-id':name},'context':{}},region_name=region,expires_in=exp,operation_name='')
    return 'k8s-aws-v1.'+base64.urlsafe_b64encode(u.encode()).decode().rstrip('=')
def k8s(id,ep,tok,path='/api/v1/namespaces'):
    h={'Authorization':'Bearer '+tok} if tok else {}
    try: r=requests.get(ep+path,headers=h,verify=False); out('k8s/'+id,r.status_code,r.headers.get('Content-Type'),r.text[:230])
    except Exception as e: out('k8s/'+id,'EXC',e)
def jwt(aud,exp=3600,**kw):
    b=lambda o:base64.urlsafe_b64encode(json.dumps(o).encode()).decode().rstrip('=')
    n=int(time.time()); cl={'aud':aud,'exp':n+exp,'iat':n-7200,'nbf':n-7200,'iss':'https://sts.windows.net/t/','oid':'11111111-1111-1111-1111-111111111111','upn':'ann@example.test','name':'Ann','appid':'22222222-2222-2222-2222-222222222222','tid':'33333333-3333-3333-3333-333333333333'}; cl.update(kw)
    cl={k:v for k,v in cl.items() if v is not None}
    return b({'alg':'RS256','typ':'JWT'})+'.'+b(cl)+'.c2ln'
SUB='/subscriptions/00000000-0000-0000-0000-000000000000'
def az(id,meth,path,tok=None,body=None,host=None,show=300,**h):
    if tok:h['Authorization']='Bearer '+tok
    if host:h['Host']=host
    r=requests.request(meth,Z+path,headers={k.replace('_','-'):v for k,v in h.items()},json=body,verify=False)
    out('az/'+id,r.status_code,r.headers.get('WWW-Authenticate'),r.headers.get('Content-Type'),r.text[:show]); return r
ARM='https://management.azure.com/'
def azure(auth):
    pfx='auth' if auth else 'noauth'; g=jwt(ARM); rg=SUB+'/resourcegroups'; v='?api-version=2021-04-01'
    az(pfx+'/good','GET',rg+v,g); az(pfx+'/none','GET',rg+v); az(pfx+'/garbage','GET',rg+v,'abc'); az(pfx+'/basic','GET',rg+v,Authorization='Basic eDp5')
    az(pfx+'/wrongaud','GET',rg+v,jwt('https://example.com/')); az(pfx+'/storage-aud-on-arm','GET',rg+v,jwt('https://storage.azure.com/')); az(pfx+'/expired','GET',rg+v,jwt(ARM,-60)); az(pfx+'/nbf-future','GET',rg+v,jwt(ARM,nbf=int(time.time())+3000)); az(pfx+'/noprincipal','GET',rg+v,jwt(ARM,oid=None,upn=None,appid=None,name=None))
    for h,p in [('acct1.blob.core.windows.net','/?comp=list'),('acct1.queue.core.windows.net','/?comp=list'),('acct1.table.core.windows.net','/Tables'),('v1.vault.azure.net','/secrets?api-version=7.4'),('cos1.documents.azure.com','/dbs'),('sb1.servicebus.windows.net','/q/messages'),('cfg1.azconfig.io','/kv?api-version=1.0'),('acct1.dfs.core.windows.net','/?resource=account'),('graph.microsoft.com','/v1.0/users')]:
        az(f'{pfx}/dp-none/{h}','GET',p,host=h,x_ms_version='2021-08-06'); az(f'{pfx}/dp-armaud/{h}','GET',p,g,host=h,x_ms_version='2021-08-06')
    r=requests.post(Z+'/33333333-3333-3333-3333-333333333333/oauth2/v2.0/token',verify=False,data={'grant_type':'client_credentials','client_id':'22222222-2222-2222-2222-222222222222','client_secret':'whatever','scope':'https://management.azure.com/.default'}); out('az/'+pfx+'/clientsecret',r.status_code,r.text[:200])
    if r.ok: az(pfx+'/clientsecret-use','GET',rg+v,r.json()['access_token'])
    r=requests.post(Z+'/33333333-3333-3333-3333-333333333333/oauth2/v2.0/token',verify=False,data={'grant_type':'client_credentials','client_id':'22222222-2222-2222-2222-222222222222','scope':'https://management.azure.com/.default'}); out('az/'+pfx+'/clientsecret-missing',r.status_code,r.text[:300])
    # app registration with a real secret
    gr=jwt('https://graph.microsoft.com'); a=az(pfx+'/graph-app','POST','/v1.0/applications',gr,{'displayName':'app1'},host='graph.microsoft.com')
    if a.ok:
        a=a.json(); p=az(pfx+'/graph-pw','POST',f"/v1.0/applications/{a['id']}/addPassword",gr,{'passwordCredential':{'displayName':'x'}},host='graph.microsoft.com'); az(pfx+'/graph-sp','POST','/v1.0/servicePrincipals',gr,{'appId':a['appId']},host='graph.microsoft.com')
        for n,s in (('right',p.json().get('secretText') if p.ok else ''),('wrong','bad')):
            r=requests.post(Z+'/33333333-3333-3333-3333-333333333333/oauth2/v2.0/token',verify=False,data={'grant_type':'client_credentials','client_id':a['appId'],'client_secret':s,'scope':'https://management.azure.com/.default'}); out('az/'+pfx+'/appsecret-'+n,r.status_code,r.text[:250])
    # SDK
    from azure.core.credentials import AccessToken
    from azure.mgmt.resource import ResourceManagementClient
    class Cr:
        def __init__(s,t): s.t=t
        def get_token(s,*a,**k): return AccessToken(s.t,int(time.time())+3600)
    for n,t in (('good',g),('expired',jwt(ARM,-60))):
        try: out(f'az/{pfx}/sdk-{n}',[x.name for x in ResourceManagementClient(Cr(t),'0'*8+'-0000-0000-0000-'+'0'*12,base_url=Z,connection_verify=False,retry_total=0).resource_groups.list()])
        except Exception as e: out(f'az/{pfx}/sdk-{n}',type(e).__name__,getattr(e,'status_code',''),getattr(getattr(e,'error',None),'code',None),str(e)[:150])
    # audit
    az(pfx+'/rg-put','PUT',rg+'/rg1'+v,g,{'location':'eastus'},show=60); az(pfx+'/vnet-bad','PUT',SUB+'/resourceGroups/rg1/providers/Microsoft.Network/virtualNetworks/v1?api-version=2023-09-01',g,{'location':'eastus','properties':{'addressSpace':{'addressPrefixes':['bad']}}},show=200); az(pfx+'/vnet-norg','PUT',SUB+'/resourceGroups/none/providers/Microsoft.Network/virtualNetworks/v1?api-version=2023-09-01',g,{'location':'eastus','properties':{}},show=200)
    az(pfx+'/st','PUT',SUB+'/resourceGroups/rg1/providers/Microsoft.Storage/storageAccounts/acct1?api-version=2023-01-01',g,{'location':'eastus','sku':{'name':'Standard_LRS'},'kind':'StorageV2'},show=60); az(pfx+'/keys','POST',SUB+'/resourceGroups/rg1/providers/Microsoft.Storage/storageAccounts/acct1/listKeys?api-version=2023-01-01',g,show=60); az(pfx+'/del-missing','DELETE',SUB+'/resourceGroups/rg1/providers/Microsoft.Network/virtualNetworks/zz?api-version=2023-09-01',g)
    now=datetime.datetime.utcnow(); f=f"eventTimestamp ge '{(now-datetime.timedelta(hours=1)).isoformat()}Z' and eventTimestamp le '{(now+datetime.timedelta(minutes=5)).isoformat()}Z'"
    r=requests.get(Z+SUB+'/providers/Microsoft.Insights/eventtypes/management/values',params={'api-version':'2015-04-01','$filter':f},headers={'Authorization':'Bearer '+g},verify=False)
    try:
        for e in r.json()['value'][:16]: out(f'az/{pfx}/actlog',e.get('operationName',{}).get('value'),e.get('status',{}).get('value'),e.get('subStatus',{}).get('value'),e.get('level'),e.get('caller'),sorted((e.get('claims') or {}).keys())[:6],e.get('httpRequest'),e.get('resourceId','')[-50:])
        out(f'az/{pfx}/actlog-full',json.dumps(r.json()['value'][0]))
    except Exception as e: out(f'az/{pfx}/actlog','EXC',e,r.text[:200])
def g(id,meth,path,tok=None,body=None,show=260,**h):
    if tok:h['Authorization']='Bearer '+tok
    r=requests.request(meth,G+path,headers=h,json=body); out('gcp/'+id,r.status_code,r.headers.get('WWW-Authenticate'),r.text[:show]); return r
def gcp(auth):
    p='auth' if auth else 'noauth'; PR='cloudemu-local'
    r=g(p+'/sa','POST',f'/v1/projects/{PR}/serviceAccounts','devtoken',{'accountId':'app-account'},80); em=f'app-account@{PR}.iam.gserviceaccount.com'
    key=json.loads(base64.b64decode(requests.post(G+f'/v1/projects/{PR}/serviceAccounts/{em}/keys',headers=ADM).json()['privateKeyData']))
    from google.auth import crypt,jwt as gj
    sg=crypt.RSASigner.from_service_account_info(key); n=int(time.time())
    def a(aud,exp=3600,iat=0,**k): d={'iss':em,'sub':em,'aud':aud,'iat':n+iat,'exp':n+iat+exp};d.update(k);return gj.encode(sg,d).decode()
    def tok(id,asrt,**e):
        r=requests.post(G+'/token',data={'grant_type':'urn:ietf:params:oauth:grant-type:jwt-bearer','assertion':asrt}); out(f'gcp/{p}/token-{id}',r.status_code,r.text[:200]); return r.json().get('access_token')
    S='https://www.googleapis.com/auth/cloud-platform'
    t=tok('good',a(key['token_uri'],scope=S)); tok('expired',a(key['token_uri'],scope=S,iat=-9000)); tok('unknown-sa',a(key['token_uri'],scope=S,iss='no@x.iam.gserviceaccount.com')); tok('wrongaud',a('https://example.com',scope=S)); gd=a(key['token_uri'],scope=S); tok('badsig',gd[:-6]+'AAAAAA')
    calls=[('compute',f'/compute/v1/projects/{PR}/global/networks'),('gcs','/storage/v1/b?project='+PR),('gcsxml','/nob/x'),('pubsub',f'/v1/projects/{PR}/topics'),('iam',f'/v1/projects/{PR}/serviceAccounts'),('sql',f'/v1/projects/{PR}/instances'),('bq',f'/bigquery/v2/projects/{PR}/datasets'),('gke',f'/v1/projects/{PR}/locations/-/clusters'),('secret',f'/v1/projects/{PR}/secrets'),('dns',f'/dns/v1/projects/{PR}/managedZones'),('run',f'/v2/projects/{PR}/locations/us-central1/services')]
    for nme,path in calls:
        h={'Host':'storage.googleapis.com'} if nme=='gcsxml' else {}
        for q,tk in (('none',None),('wrong','ya29.nope'),('good',t),('selfjwt',a('https://storage.googleapis.com/')),('selfjwt-exp',a('https://storage.googleapis.com/',iat=-9000))): g(f'{p}/{q}/{nme}','GET',path,tk,show=170 if q=='good' else 300,**h)
    from google.cloud import storage; from google.oauth2.credentials import Credentials
    for q,tk in (('good',t),('wrong','bad')):
        try: out(f'gcp/{p}/sdk-{q}',[b.name for b in storage.Client(project=PR,credentials=Credentials(tk),client_options={'api_endpoint':G}).list_buckets(retry=None)])
        except Exception as e: out(f'gcp/{p}/sdk-{q}',type(e).__module__,type(e).__name__,str(e)[:200])
    N=f'/compute/v1/projects/{PR}/global/networks'; g(p+'/net','POST',N,t,{'name':'n1','autoCreateSubnetworks':False},60); g(p+'/net-dup','POST',N,t,{'name':'n1','autoCreateSubnetworks':False}); g(p+'/net-del','DELETE',N+'/zz',t); g(p+'/net-anon','POST',N,None,{'name':'n-anon'}); g(p+'/topic','PUT',f'/v1/projects/{PR}/topics/t1',t,{},60); g(p+'/topic-dup','PUT',f'/v1/projects/{PR}/topics/t1',t,{}); g(p+'/b','POST','/storage/v1/b?project='+PR,t,{'name':'gate-gb'},60); g(p+'/b-dup','POST','/storage/v1/b?project='+PR,t,{'name':'gate-gb'})
    r=requests.post(G+'/v2/entries:list',headers={'Authorization':'Bearer '+(t or 'devtoken')},json={'resourceNames':['projects/'+PR],'orderBy':'timestamp desc','pageSize':50})
    try:
        for e in r.json().get('entries',[]): pp=e.get('protoPayload',{}); out(f'gcp/{p}/audit',pp.get('methodName'),pp.get('serviceName'),pp.get('resourceName'),pp.get('authenticationInfo'),pp.get('status'),e.get('severity'),e.get('logName','')[-40:],e.get('resource',{}).get('type'))
    except Exception as e: out(f'gcp/{p}/audit','EXC',e,r.text[:200])
    return t,sg,em
def k8sall(auth,t):
    p='auth' if auth else 'noauth'
    c('iam').create_role(RoleName='eks',AssumeRolePolicyDocument=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"eks.amazonaws.com"},"Action":"sts:AssumeRole"}]}))
    role=c('iam').get_role(RoleName='eks')['Role']['Arn']; ec2=c('ec2'); vpc=ec2.create_vpc(CidrBlock='10.0.0.0/16')['Vpc']['VpcId']; sn=[ec2.create_subnet(VpcId=vpc,CidrBlock=f'10.0.{i}.0/24',AvailabilityZone='us-east-1'+z)['Subnet']['SubnetId'] for i,z in enumerate('ab')]
    for r in ('us-east-1',):
        T(p+'/eks-create',lambda:c('eks').create_cluster(name='c1',version='1.32',roleArn=role,resourcesVpcConfig={'subnetIds':sn})); T(p+'/eks-create2',lambda:c('eks').create_cluster(name='c2',version='1.31',roleArn=role,resourcesVpcConfig={'subnetIds':sn}))
    ep=c('eks').describe_cluster(name='c1')['cluster']; e1=ep.get('endpoint'); e2=c('eks').describe_cluster(name='c2')['cluster']['endpoint']; out('k8s/ep',ep.get('status'),e1)
    k8s(p+'/eks-good',e1,eks_token('c1')); k8s(p+'/eks-othercluster',e1,eks_token('c2')); k8s(p+'/eks-wrongsecret',e1,eks_token('c1',s='nope')); k8s(p+'/eks-unknown',e1,eks_token('c1',k='AKIAUNKNOWN000000001')); k8s(p+'/eks-otherregion',e1,eks_token('c1','eu-west-1')); k8s(p+'/eks-gcptoken',e1,t or 'x'); k8s(p+'/eks-none',e1,None); k8s(p+'/eks131-none',e2,None); k8s(p+'/eks-garbage',e1,'k8s-aws-v1.!!'); k8s(p+'/eks-admin',e1,'devtoken'); 
    tk=eks_token('c1',exp=1); time.sleep(2.2); k8s(p+'/eks-exp1',e1,tk)
    acct=c('sts').get_caller_identity()['Account']
    c('iam').create_role(RoleName='r9',AssumeRolePolicyDocument=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":f"arn:aws:iam::{acct}:root"},"Action":"sts:AssumeRole"}]}))
    a=c('sts').assume_role(RoleArn=f'arn:aws:iam::{acct}:role/r9',RoleSessionName='s')['Credentials']; k8s(p+'/eks-role',e1,eks_token('c1',k=a['AccessKeyId'],s=a['SecretAccessKey'],t=a['SessionToken'])); k8s(p+'/eks-role-tampered',e1,eks_token('c1',k=a['AccessKeyId'],s=a['SecretAccessKey'],t=a['SessionToken'][:-4]+'AAAA'))
    r=g(p+'/gke','POST','/v1/projects/cloudemu-local/locations/us-central1/clusters',t,{'cluster':{'name':'g1','initialNodeCount':1}},80); d=requests.get(G+'/v1/projects/cloudemu-local/locations/us-central1/clusters/g1',headers={'Authorization':'Bearer '+t}).json(); e=d.get('endpoint',''); e=e if e.startswith('http') else 'https://'+e; out('k8s/gkeep',e)
    for n,tk in (('good',t),('none',None),('wrong','ya29.no'),('ekstok',eks_token('c1')),('admin','devtoken')): k8s(f'{p}/gke-{n}',e,tk)
    gz=jwt(ARM); x=SUB+'/resourceGroups/rgk/providers/Microsoft.ContainerService/managedClusters/a1'; az(p+'/rgk','PUT',SUB+'/resourcegroups/rgk?api-version=2021-04-01',gz,{'location':'eastus'},show=30); az(p+'/aks','PUT',x+'?api-version=2024-05-01',gz,{'location':'eastus','identity':{'type':'SystemAssigned'},'properties':{'dnsPrefix':'a','agentPoolProfiles':[{'name':'n','count':1,'vmSize':'Standard_B2s','mode':'System'}]}},show=60)
    r=requests.post(Z+x+'/listClusterUserCredential?api-version=2024-05-01',headers={'Authorization':'Bearer '+gz},verify=False)
    kc=base64.b64decode(r.json()['kubeconfigs'][0]['value']).decode(); e=re.search(r'server: *"?([^\s"]+)',kc)[1]; m=re.search(r' token: *"?([^\s"]+)',kc); tk=m and m[1]
    for n,q in (('good',tk),('none',None),('wrong','x'),('eks',eks_token('c1')),('arm',gz)): k8s(f'{p}/aks-{n}',e,q)
def noauth_aws():
    matrix('off-junk',k='test',s='test'); 
    T('aws/off/anon-s3',lambda:requests.get(A+'/').status_code,str)
    s=c('s3','test','test'); s.create_bucket(Bucket='off'); s.put_object(Bucket='off',Key='k',Body=b'1')
    for q,kw in (('v4',dict(signature_version='s3v4')),('v2',dict(signature_version='s3'))):
        r=requests.get(c('s3','x','y',**kw).generate_presigned_url('get_object',Params={'Bucket':'off','Key':'k'})); out('aws/off/presign-'+q,r.status_code,r.text[:200])
    T('aws/off/token',lambda:c('sts','ASIAFOO','x','tok').get_caller_identity()['Arn'],str)
def regions():
    RS=['us-east-1','eu-west-1','ap-south-1']
    for i,r in enumerate(RS):
        o=dict(k='test',s='test',r=r)
        T(f'reg/{r}/sqs',lambda:c('sqs',**o).create_queue(QueueName='same')['QueueUrl'],str); T(f'reg/{r}/sns',lambda:c('sns',**o).create_topic(Name='same')['TopicArn'],str)
        T(f'reg/{r}/ddb',lambda:c('dynamodb',**o).create_table(TableName='same',KeySchema=[{'AttributeName':'id','KeyType':'HASH'}],AttributeDefinitions=[{'AttributeName':'id','AttributeType':'S'}],BillingMode='PAY_PER_REQUEST')['TableDescription']['TableArn'],str); T(f'reg/{r}/ddbput',lambda:c('dynamodb',**o).put_item(TableName='same',Item={'id':{'S':r}}))
        T(f'reg/{r}/ssm',lambda:c('ssm',**o).put_parameter(Name='/same',Value=r,Type='String')); T(f'reg/{r}/secret',lambda:c('secretsmanager',**o).create_secret(Name='same',SecretString=r)['ARN'],str); T(f'reg/{r}/logs',lambda:c('logs',**o).create_log_group(logGroupName='same')); T(f'reg/{r}/ecr',lambda:c('ecr',**o).create_repository(repositoryName='same')['repository']['repositoryUri'],str); T(f'reg/{r}/ec2',lambda:c('ec2',**o).create_vpc(CidrBlock=f'10.{i}.0.0/16')['Vpc']['VpcId'],str); T(f'reg/{r}/sg',lambda:c('ec2',**o).describe_availability_zones()['AvailabilityZones'][0]['ZoneName'],str)
        T(f'reg/{r}/kms',lambda:c('kms',**o).create_key()['KeyMetadata']['Arn'],str); T(f'reg/{r}/sfnrds',lambda:c('kinesis',**o).create_stream(StreamName='same',ShardCount=1))
        T(f'reg/{r}/s3',lambda:c('s3',**o).create_bucket(Bucket='b-'+r,**({} if r=='us-east-1' else {'CreateBucketConfiguration':{'LocationConstraint':r}}))); T(f'reg/{r}/s3same',lambda:c('s3',**o).create_bucket(Bucket='b-dup',**({} if r=='us-east-1' else {'CreateBucketConfiguration':{'LocationConstraint':r}})))
        T(f'reg/{r}/s3mism',lambda:c('s3',**o).create_bucket(Bucket='b-mm-'+r,CreateBucketConfiguration={'LocationConstraint':'us-west-2'}))
def regcheck(tag):
    for r in ['us-east-1','eu-west-1','ap-south-1','us-west-2']:
        o=dict(k='test',s='test',r=r)
        T(f'{tag}/{r}/state',lambda:[c('sqs',**o).list_queues().get('QueueUrls'),len(c('sns',**o).list_topics()['Topics']),[x['id']['S'] for x in c('dynamodb',**o).scan(TableName='same')['Items']],c('ssm',**o).get_parameter(Name='/same')['Parameter']['Value'],c('secretsmanager',**o).get_secret_value(SecretId='same')['SecretString'],len(c('logs',**o).describe_log_groups()['logGroups']),len(c('ecr',**o).describe_repositories()['repositories']),[v['CidrBlock'] for v in c('ec2',**o).describe_vpcs()['Vpcs']],len(c('kms',**o).list_keys()['Keys']),c('kinesis',**o).list_streams()['StreamNames']],str)
    T(tag+'/loc',lambda:[c('s3','t','t').get_bucket_location(Bucket='b-'+r)['LocationConstraint'] for r in ('us-east-1','eu-west-1','ap-south-1')],str)
    for sr in ('us-east-1','ap-south-1'):
        r=requests.get(c('s3','t','t',r=sr,signature_version='s3v4').generate_presigned_url('list_objects_v2',Params={'Bucket':'b-eu-west-1'}),allow_redirects=False); out(f'{tag}/presign-{sr}-on-eu',r.status_code,r.text[:250])
    T(tag+'/s3-us-client-eu-bucket',lambda:c('s3','t','t').list_objects_v2(Bucket='b-eu-west-1')['ResponseMetadata']['HTTPHeaders'].get('x-amz-bucket-region'),str)
def crosshost():
    from botocore.auth import SigV4Auth,S3SigV4Auth; from botocore.awsrequest import AWSRequest; from botocore.credentials import Credentials as C
    def x(id,svc,signreg,host,body,h=None,k='AKIAADMIN00000000001',s='adminsecret',meth='POST',path='/'):
        q=AWSRequest(meth,'http://'+host+path,data=body,headers=h or {}); (S3SigV4Auth if svc=='s3' else SigV4Auth)(C(k,s),svc,signreg).add_auth(q); hh=dict(q.headers); hh['Host']=host
        r=requests.request(meth,A+path,data=body,headers=hh); out('cross/'+id,r.status_code,r.text[:300])
    F={'Content-Type':'application/x-www-form-urlencoded; charset=utf-8'}; J={'Content-Type':'application/x-amz-json-1.0','X-Amz-Target':'DynamoDB_20120810.ListTables'}
    x('ec2-same','ec2','eu-west-1','ec2.eu-west-1.amazonaws.com','Action=DescribeVpcs&Version=2016-11-15',F); x('ec2-eu-signed-us-host','ec2','eu-west-1','ec2.us-east-1.amazonaws.com','Action=DescribeVpcs&Version=2016-11-15',F); x('ddb','dynamodb','eu-west-1','dynamodb.us-east-1.amazonaws.com','{}',J); x('lambda','lambda','eu-west-1','lambda.us-east-1.amazonaws.com','',None,meth='GET',path='/2015-03-31/functions/'); x('s3','s3','eu-west-1','s3.us-east-1.amazonaws.com','',None,meth='GET'); x('sts','sts','eu-west-1','sts.us-east-1.amazonaws.com','Action=GetCallerIdentity&Version=2011-06-15',F); x('iam-eu','iam','eu-west-1','iam.amazonaws.com','Action=ListUsers&Version=2010-05-08',F); x('wrong-service','sqs','us-east-1','ec2.us-east-1.amazonaws.com','Action=DescribeVpcs&Version=2016-11-15',F)
def cli():
    env=dict(PATH=os.environ['PATH'],HOME='/tmp/h',AWS_ACCESS_KEY_ID='test',AWS_SECRET_ACCESS_KEY='test',AWS_ENDPOINT_URL=A,AWS_CONFIG_FILE='/dev/null',AWS_SHARED_CREDENTIALS_FILE='/dev/null',AWS_EC2_METADATA_DISABLED='true')
    def q(id,cmd):
        r=subprocess.run('aws '+cmd,shell=True,env=env,capture_output=True,text=True); out('cli/'+id,r.returncode,(r.stdout+r.stderr).strip())
    for r in ('us-east-1','eu-west-1','ap-south-1','us-nowhere-9'): q('ssm-'+r,f'ssm get-parameter --name /same --query Parameter.ARN --output text --region {r}'); q('q-'+r,f'sqs get-queue-url --queue-name same --output text --region {r}'); q('s3ls-'+r,f's3 ls s3://b-eu-west-1 --region {r}'); q('vpc-'+r,f'ec2 describe-vpcs --query Vpcs[].CidrBlock --output text --region {r}')
def s3metrics():
    s=c('s3','test','test'); s.create_bucket(Bucket='gate-mm'); s.create_bucket(Bucket='gate-nn')
    s.put_bucket_metrics_configuration(Bucket='gate-mm',Id='all',MetricsConfiguration={'Id':'all'}); s.put_bucket_metrics_configuration(Bucket='gate-mm',Id='pre',MetricsConfiguration={'Id':'pre','Filter':{'Prefix':'a/'}})
    cw=c('cloudwatch','test','test')
    cw.put_metric_alarm(AlarmName='al4',Namespace='AWS/S3',MetricName='4xxErrors',Dimensions=[{'Name':'BucketName','Value':'gate-mm'},{'Name':'FilterId','Value':'all'}],Statistic='Sum',Period=60,EvaluationPeriods=1,Threshold=0,ComparisonOperator='GreaterThanThreshold')
    s.put_object(Bucket='gate-mm',Key='a/1',Body=b'x'*100); s.put_object(Bucket='gate-mm',Key='b/1',Body=b'x'*10); s.get_object(Bucket='gate-mm',Key='a/1')['Body'].read(); s.list_objects_v2(Bucket='gate-mm'); s.head_object(Bucket='gate-mm',Key='a/1'); s.delete_object(Bucket='gate-mm',Key='b/1'); s.put_object(Bucket='gate-nn',Key='q',Body=b'1')
    for k in ('zz','a/zz'): T('s3m/404',lambda:s.get_object(Bucket='gate-mm',Key=k))
    requests.get(s.generate_presigned_url('get_object',Params={'Bucket':'gate-mm','Key':'a/1'}),headers={'Range':'bytes=0-9'}); s.delete_objects(Bucket='gate-mm',Delete={'Objects':[{'Key':'zzz'}]}); s.copy_object(Bucket='gate-mm',Key='a/2',CopySource='gate-mm/a/1')
    now=datetime.datetime.utcnow(); 
    for m in sorted(cw.list_metrics(Namespace='AWS/S3')['Metrics'],key=str):
        st=cw.get_metric_statistics(Namespace='AWS/S3',MetricName=m['MetricName'],Dimensions=m['Dimensions'],StartTime=now-datetime.timedelta(minutes=10),EndTime=now+datetime.timedelta(minutes=5),Period=3600,Statistics=['Sum','SampleCount','Average'])['Datapoints']
        out('s3m',m['MetricName'],[d['Value'] for d in m['Dimensions']],[(d['Sum'],d['SampleCount'],d['Unit']) for d in st])
    a=cw.describe_alarms(AlarmNames=['al4'])['MetricAlarms'][0]; out('s3m/alarm',a['StateValue'],a.get('StateReason'))
open('/tmp/'+TAG+'.log','w').close()
def sec(n,f):
    try: return f()
    except Exception as e:
        import traceback; out('CRASH/'+n,type(e).__name__,e,traceback.format_exc()[-300:])
def two():
    iam=c('iam'); acct=c('sts').get_caller_identity()['Account']
    iam.create_role(RoleName='r1',AssumeRolePolicyDocument=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":f"arn:aws:iam::{acct}:root"},"Action":"sts:AssumeRole"}]}))
    iam.put_role_policy(RoleName='r1',PolicyName='p',PolicyDocument=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"*","Resource":"*"}]}))
    c('s3').create_bucket(Bucket='gate-a'); c('s3').put_object(Bucket='gate-a',Key='x/1',Body=b'one')
    a=c('sts').assume_role(RoleArn=f'arn:aws:iam::{acct}:role/r1',RoleSessionName='short',DurationSeconds=900 if TAG=='x' else 2)['Credentials']; R=dict(k=a['AccessKeyId'],s=a['SecretAccessKey'],t=a['SessionToken'])
    T('exp/before',lambda:c('sts',**R).get_caller_identity()['Arn'],str); u=c('s3',**R,signature_version='s3v4').generate_presigned_url('get_object',Params={'Bucket':'gate-a','Key':'x/1'}); time.sleep(3)
    matrix('expired',**R); r=requests.get(u); out('exp/presigned',r.status_code,r.text[:200])
    iam.create_user(UserName='bob'); k=iam.create_access_key(UserName='bob')['AccessKey']; B=dict(k=k['AccessKeyId'],s=k['SecretAccessKey'])
    c('sns',**B).create_topic(Name='by-bob')
    iam.update_access_key(UserName='bob',AccessKeyId=k['AccessKeyId'],Status='Inactive'); out('inactive/list',[(x['Status']) for x in iam.list_access_keys(UserName='bob')['AccessKeyMetadata']])
    T('inactive/sqs-create',lambda:c('sqs',**B).create_queue(QueueName='made-with-inactive-key')['QueueUrl'],str)
    sp=c('sts').assume_role(RoleArn=f'arn:aws:iam::{acct}:role/r1',RoleSessionName='sp',Policy=json.dumps({"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":"s3:GetObject","Resource":"*"}]}))
    SP=sp['Credentials']; SP=dict(k=SP['AccessKeyId'],s=SP['SecretAccessKey'],t=SP['SessionToken'])
    T('sesspol/iam-create-user',lambda:c('iam',**SP).create_user(UserName='evil')['User']['Arn'],str)
    T('ct/by-bob',lambda:[(e['EventName'],e.get('Username')) for e in c('cloudtrail').lookup_events(LookupAttributes=[{'AttributeKey':'Username','AttributeValue':'bob'}])['Events']],str)
    for n in ('CreateTopic','CreateUser'): T('ct/'+n,lambda:[(e.get('Username'),json.dumps(json.loads(e['CloudTrailEvent']).get('userIdentity'))) for e in c('cloudtrail').lookup_events(LookupAttributes=[{'AttributeKey':'EventName','AttributeValue':n}])['Events'][:1]],str)
    pp=c('s3',signature_version='s3v4').generate_presigned_post('gate-a','form/1',ExpiresIn=60); r=requests.post(pp['url'],data=pp['fields'],files={'file':b'z'}); out('post/right',r.status_code,r.text)
def s3reg():
    for r in ('eu-west-1',): 
        s=c('s3','t','t',r=r); s.create_bucket(Bucket='b-eu',CreateBucketConfiguration={'LocationConstraint':r}); s.put_object(Bucket='b-eu',Key='k',Body=b'1')
    u=c('s3','t','t')
    T('s3reg/us-head',lambda:u.head_bucket(Bucket='b-eu')); T('s3reg/us-loc',lambda:u.get_bucket_location(Bucket='b-eu')['LocationConstraint'],str); T('s3reg/us-get',lambda:u.get_object(Bucket='b-eu',Key='k')); T('s3reg/us-create-again',lambda:u.create_bucket(Bucket='b-eu')); T('s3reg/us-listbuckets',lambda:[(b['Name'],b.get('BucketRegion')) for b in u.list_buckets()['Buckets']],str)
    r=requests.head(A+'/b-eu'); out('s3reg/raw-head',r.status_code,r.headers.get('x-amz-bucket-region'))
    u.create_bucket(Bucket='b-west',CreateBucketConfiguration={'LocationConstraint':'us-west-2'}); T('s3reg/west-from-east',lambda:u.get_bucket_location(Bucket='b-west')['LocationConstraint'],str); T('s3reg/west-from-west',lambda:c('s3','t','t',r='us-west-2').list_objects_v2(Bucket='b-west')['KeyCount'],str)
    T('s3reg/eu-constraint-west',lambda:c('s3','t','t',r='eu-west-1').create_bucket(Bucket='b-ill',CreateBucketConfiguration={'LocationConstraint':'us-west-2'})); T('s3reg/eu-none',lambda:c('s3','t','t',r='eu-west-1').create_bucket(Bucket='b-ill2'))
start('--enforce-auth'); seed(); sec('two',two); stop()
start(); sec('m',s3metrics); sec('s3reg',s3reg); stop()
EOP
for t in base head; do timeout 900 /tmp/v/bin/python /tmp/p.py $t /tmp/ce-$t 2>&1 | grep -vE 'Deprecat|utcnow' ; tail -3 /tmp/$t.log | cut -c1-300; done
