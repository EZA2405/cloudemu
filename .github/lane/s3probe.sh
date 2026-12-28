set +e
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_EC2_METADATA_DISABLED=true AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_PAGER=
D=$(mktemp -d); go build -o $D/ce ./cmd/cloudemu || exit 1
cat > $D/p.py <<'ENDOFFILE'
import hashlib,hmac,http.client,datetime,socket,os,sys,json,re
AK,SK="AKIAADMIN00000000001","adminsecret"
H=lambda b:hashlib.sha256(b).hexdigest()
def hm(k,m):return hmac.new(k,m.encode(),hashlib.sha256).digest()
def key(d):
    k=hm(("AWS4"+SK).encode(),d)
    for x in("us-east-1","s3","aws4_request"):k=hm(k,x)
    return k
def seed(method,path,q,h,sha):
    now=datetime.datetime.utcnow().strftime("%Y%m%dT%H%M%SZ");d=now[:8]
    h=dict(h);h["host"]="127.0.0.1:%d"%PORT;h["x-amz-date"]=now;h["x-amz-content-sha256"]=sha
    s=sorted(k.lower() for k in h);lh={k.lower():v for k,v in h.items()}
    cr="\n".join([method,path,q]+["%s:%s"%(k,lh[k]) for k in s]+["",";".join(s),sha])
    scope=d+"/us-east-1/s3/aws4_request"
    sig=hmac.new(key(d),"\n".join(["AWS4-HMAC-SHA256",now,scope,H(cr.encode())]).encode(),hashlib.sha256).hexdigest()
    h["authorization"]="AWS4-HMAC-SHA256 Credential=%s/%s,SignedHeaders=%s,Signature=%s"%(AK,scope,";".join(s),sig)
    return h,sig,now,scope,d
def req(method,path,q="",h={},body=b"",sha=None,mk=None):
    hh,sig,now,scope,d=seed(method,path,q,h,sha or H(body))
    if mk:body=mk(sig,now,scope,d)
    c=http.client.HTTPConnection("127.0.0.1",PORT,timeout=60)
    c.request(method,path+("?"+q if q else ""),body,hh)
    r=c.getresponse();b=r.read();return r.status,b,dict((k.lower(),v) for k,v in r.getheaders())
def chain(data,trailer=None,mode="aws",size=65536,drop_last=False,tamper=False):
    def mk(prev,now,scope,d):
        out=b"";k=key(d)
        for c in [data[i:i+size] for i in range(0,len(data),size)]+[b""]:
            prev=hmac.new(k,"\n".join(["AWS4-HMAC-SHA256-PAYLOAD",now,scope,prev,H(b""),H(c)]).encode(),hashlib.sha256).hexdigest()
            if not c and drop_last:break
            if tamper and c:c=b"X"+c[1:]
            out+=b"%x;chunk-signature=%s\r\n"%(len(c),prev.encode())+(c+b"\r\n" if c else b"")
        if trailer:
            sg=hmac.new(k,"\n".join(["AWS4-HMAC-SHA256-TRAILER",now,scope,prev,H((trailer+"\n").encode())]).encode(),hashlib.sha256).hexdigest()
            if mode=="aws":out+=("%s\r\nx-amz-trailer-signature:%s\r\n"%(trailer,sg)).encode()
            else:out+=("%s\n\r\nx-amz-trailer-signature:%s\r\n"%(trailer,sg)).encode()
        return out+b"\r\n"
    return mk
def show(n,r,want=None,p=None):
    s=r[0];code=re.search(rb"<Code>(.*?)</Code>",r[1]);line="%-46s PUT %s %s"%(n,s,code.group(1).decode() if code else "")
    if p:
        g=req("GET",p);ok=g[0]==200 and g[1]==want
        line+=" | GET %s same=%s len=%d enc=%s"%(g[0],ok,len(g[1]),g[2].get("content-encoding"))
    print(line,flush=True)
U="STREAMING-UNSIGNED-PAYLOAD-TRAILER";S="STREAMING-AWS4-HMAC-SHA256-PAYLOAD"
def uns(data,trailer="x-amz-checksum-crc32:AAAAAA==\r\n"):
    return lambda *a:(b"%x\r\n"%len(data)+data+b"\r\n" if data else b"")+b"0\r\n"+trailer.encode()+b"\r\n"
for PORT in (64711,64712):
    print("==== port",PORT,"enforce" if PORT==64712 else "open",flush=True)
    print(req("PUT","/bkt")[0])
    D=b"hello world\n"*9000;L=str(len(D));E={"content-encoding":"aws-chunked"}
    def t(n,k,h,mk,want,sha):show(n,req("PUT","/bkt/"+k,h=h,sha=sha,mk=mk),want,"/bkt/"+k)
    t("unsigned trailer","u1",{**E,"x-amz-decoded-content-length":L},uns(D),D,U)
    t("signed","s1",{**E,"x-amz-decoded-content-length":L},chain(D),D,S)
    t("signed no content-encoding","s2",{"x-amz-decoded-content-length":L},chain(D),D,S)
    t("signed trailer (AWS docs form)","s3",{**E,"x-amz-decoded-content-length":L},chain(D,"x-amz-checksum-crc32c:sOO8/Q=="),D,S+"-TRAILER")
    t("signed trailer (newline, blank line, signature)","s4",{**E,"x-amz-decoded-content-length":L},chain(D,"x-amz-checksum-crc32c:sOO8/Q==","minio"),D,S+"-TRAILER")
    t("signed tampered chunk","s5",{**E,"x-amz-decoded-content-length":L},chain(D,tamper=True),D,S)
    t("signed last chunk dropped","s6",{**E,"x-amz-decoded-content-length":L},chain(D,drop_last=True),D,S)
    t("decoded length +1","l1",{**E,"x-amz-decoded-content-length":str(len(D)+1)},uns(D),D,U)
    t("decoded length -1","l2",{**E,"x-amz-decoded-content-length":str(len(D)-1)},uns(D),D,U)
    t("decoded length missing","l3",E,uns(D),D,U)
    t("wrong checksum in the trailer","c1",{**E,"x-amz-decoded-content-length":L},uns(D,"x-amz-checksum-crc32:////////\r\n"),D,U)
    t("empty unsigned","e1",{**E,"x-amz-decoded-content-length":"0"},uns(b""),b"",U)
    t("empty signed","e2",{**E,"x-amz-decoded-content-length":"0"},chain(b""),b"",S)
    t("gzip,aws-chunked","g1",{"content-encoding":"gzip,aws-chunked","x-amz-decoded-content-length":L},uns(D),D,U)
    t("aws-chunked,gzip","g2",{"content-encoding":"aws-chunked,gzip","x-amz-decoded-content-length":L},uns(D),D,U)
    look=uns(b"hello")()
    show("plain object that looks like chunks",req("PUT","/bkt/p1",body=look),look,"/bkt/p1")
    show("same, x-amz-content-sha256 UNSIGNED-PAYLOAD",req("PUT","/bkt/p2",sha="UNSIGNED-PAYLOAD",mk=lambda *a:look),look,"/bkt/p2")
    show("plain body with content-encoding aws-chunked",req("PUT","/bkt/p3",h=E,body=b"plain"),b"plain","/bkt/p3")
    r=req("POST","/bkt/m","uploads=");u=re.search(rb"<UploadId>(.*?)<",r[1]).group(1).decode();P=D*60;tags=""
    for i,(x,mk,sh) in enumerate([(P,uns(P),U),(D,chain(D),S)],1):
        r=req("PUT","/bkt/m","partNumber=%d&uploadId=%s"%(i,u),{**E,"x-amz-decoded-content-length":str(len(x))},sha=sh,mk=mk);print("part",i,r[0],r[2].get("etag"),hashlib.md5(x).hexdigest())
        tags+="<Part><PartNumber>%d</PartNumber><ETag>%s</ETag></Part>"%(i,r[2].get("etag"))
    r=req("PUT","/bkt/m","partNumber=3&uploadId="+u,{**E,"x-amz-decoded-content-length":"9"},sha=U,mk=uns(D));print("part wrong length",r[0],r[1][:120])
    show("complete",req("POST","/bkt/m","uploadId="+u,body=("<CompleteMultipartUpload>"+tags+"</CompleteMultipartUpload>").encode()),P+D,"/bkt/m")
    x=b"<Delete><Object><Key>u1</Key></Object></Delete>"
    r=req("POST","/bkt","delete=",{**E,"x-amz-decoded-content-length":str(len(x))},sha=U,mk=uns(x));print("DeleteObjects chunked",r[0],r[1][:150])
    # truncated: the connection ends in the middle, an older object must stay
    req("PUT","/bkt/t1",body=b"old");full=uns(D)();h,*_=seed("PUT","/bkt/t1","",{**E,"x-amz-decoded-content-length":L},U)
    s=socket.create_connection(("127.0.0.1",PORT));s.sendall(("PUT /bkt/t1 HTTP/1.1\r\n"+"".join("%s: %s\r\n"%kv for kv in h.items())+"content-length: %d\r\n\r\n"%len(full)).encode()+full[:50000]);s.shutdown(socket.SHUT_WR)
    try:print("truncated:",s.recv(400).split(b"\r\n")[0])
    except Exception as e:print(e)
    g=req("GET","/bkt/t1");print("after truncated upload:",g[0],g[1][:20])
    t("framing cut, content-length right","t2",{**E,"x-amz-decoded-content-length":L},lambda *a:full[:50000],D,U)
def rss(pid):return re.search(r"VmHWM:\s+(\d+)",open("/proc/%s/status"%pid).read()).group(1)
if len(sys.argv)>2:
    B=b"z"*(400<<20)
    for PORT,pid in ((64713,sys.argv[1]),(64714,sys.argv[2])):
        req("PUT","/bkt");
        if PORT==64713:r=req("PUT","/bkt/big",body=B)
        else:r=req("PUT","/bkt/big",h={**E,"x-amz-decoded-content-length":str(len(B))},sha=U,mk=uns(B))
        print("400 MB",("plain" if PORT==64713 else "chunked"),r[0],"peak kB",rss(pid),flush=True)
ENDOFFILE
for p in 64711 64712 64713 64714 64715; do f=; [ $p = 64712 ] && f='--enforce-auth --admin-token tok'
$D/ce serve --providers aws --aws-port $p --k8s-port $((p+20)) $f > $D/log$p 2>&1 & eval P$p=$!
for i in $(seq 60); do curl -s -o /dev/null http://127.0.0.1:$p/_cloudemu/health && break; sleep 0.3; done; tail -2 $D/log$p; done
curl -s -XPOST -H 'Authorization: Bearer tok' http://127.0.0.1:64712/_cloudemu/seed -d '{"iamUsers":[{"name":"admin","accessKeys":[{"accessKeyId":"AKIAADMIN00000000001","secretAccessKey":"adminsecret"}]}]}'; echo
AWS_ACCESS_KEY_ID=AKIAADMIN00000000001 AWS_SECRET_ACCESS_KEY=adminsecret aws --endpoint-url http://127.0.0.1:64712 iam list-users --query 'Users[].UserName' --output text
python3 -W ignore $D/p.py $P64713 $P64714
echo '== aws cli'; aws --version; head -c 20000000 /dev/urandom > $D/big; echo hi > $D/f
for p in 64715 64712; do [ $p = 64712 ] && export AWS_ACCESS_KEY_ID=AKIAADMIN00000000001 AWS_SECRET_ACCESS_KEY=adminsecret
A="aws --endpoint-url http://127.0.0.1:$p"; $A s3 mb s3://cli; for f in f big; do $A s3 cp $D/$f s3://cli/$f --no-progress; $A s3 cp s3://cli/$f $D/out --no-progress; cmp $D/$f $D/out && echo SAME $f; done; done
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test
A='aws --endpoint-url http://127.0.0.1:64715'
$A s3api create-bucket --bucket eu --create-bucket-configuration LocationConstraint=EU; $A s3api get-bucket-location --bucket eu; $A s3api head-bucket --bucket eu --region eu-west-1
for d in lt volspec; do mkdir -p $D/$d; done
cat > $D/lt/provider.tf <<'ENDOFFILE'
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}
variable "endpoint" { type = string }
variable "tag_value" { type = string }
provider "aws" {
  access_key                  = "test"
  secret_key                  = "test"
  region                      = "us-east-1"
  s3_use_path_style           = true
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  endpoints {
    ec2   = var.endpoint
    sts   = var.endpoint
    s3    = var.endpoint
    elbv2 = var.endpoint
    iam   = var.endpoint
  }
}
ENDOFFILE
cp $D/lt/provider.tf $D/volspec/
cat > $D/lt/main.tf <<'ENDOFFILE'
resource "aws_launch_template" "one" {
  name          = "one"
  image_id      = "ami-12345678"
  instance_type = "t3.small"
  tags          = { v = var.tag_value }
}
resource "aws_launch_template" "tagged" {
  name                   = "tagged"
  image_id               = "ami-12345678"
  instance_type          = var.tag_value == "v2" ? "t3.large" : "t3.small"
  update_default_version = true
  tag_specifications {
    resource_type = "instance"
    tags          = { from = "template" }
  }
}
resource "aws_instance" "a" {
  launch_template { id = aws_launch_template.one.id }
}
resource "aws_instance" "b" {
  launch_template {
    name    = aws_launch_template.tagged.name
    version = "$Latest"
  }
  tags = { own = var.tag_value }
}
ENDOFFILE
cat > $D/volspec/main.tf <<'ENDOFFILE'
resource "aws_launch_template" "vol" {
  name          = "vol"
  image_id      = "ami-12345678"
  instance_type = "t3.small"
  tag_specifications {
    resource_type = "instance"
    tags          = { a = "1" }
  }
  tag_specifications {
    resource_type = "volume"
    tags          = { a = "1" }
  }
}
ENDOFFILE
# terraform configurations, run with tofu
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY
for d in lt volspec; do echo "== tofu $d"; cd $D/$d; export TF_VAR_endpoint=http://127.0.0.1:64715 TF_VAR_tag_value=v1
tofu init -no-color >/dev/null || echo INIT FAILED; tofu apply -auto-approve -no-color | tail -5
tofu plan -detailed-exitcode -no-color | grep -vi refreshing | tail -40; echo "plan exit ${PIPESTATUS[0]}"
export TF_VAR_tag_value=v2; tofu apply -auto-approve -no-color | grep -E '^ +[#~+-]|Apply|Error|forces' | head -40
tofu plan -detailed-exitcode -no-color | grep -vi refreshing | tail -30; echo "plan2 exit ${PIPESTATUS[0]}"
tofu destroy -auto-approve -no-color | tail -2; done
kill $P64711 $P64712 $P64713 $P64714 $P64715; true
