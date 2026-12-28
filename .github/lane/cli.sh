set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
python3 -m venv /tmp/v && /tmp/v/bin/pip -q install boto3 requests
mkdir -p /tmp/home; export HOME=/tmp/home AWS_CONFIG_FILE=/tmp/home/c AWS_SHARED_CREDENTIALS_FILE=/tmp/home/k AWS_EC2_METADATA_DISABLED=true
export AWS_ACCESS_KEY_ID=AKIAABCDEFGHIJKLMNOP AWS_SECRET_ACCESS_KEY=fakesecret AWS_DEFAULT_REGION=us-east-1
export HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 NO_PROXY=127.0.0.1
head -c 300000 /dev/urandom > /tmp/f; head -c 20000000 /dev/urandom > /tmp/big
aws --version
for mode in open enforced; do
  flags=; [ $mode = open ] || flags="--enforce-auth --admin-token=t0k"
  /tmp/cloudemu serve $flags > /tmp/serve.log 2>&1 & pid=$!
  sleep 4
  [ $mode = open ] || curl -sf --noproxy '*' -H 'Authorization: Bearer t0k' -d '{"iamUsers":[{"name":"admin","accessKeys":[{"accessKeyId":"AKIAABCDEFGHIJKLMNOP","secretAccessKey":"fakesecret"}]}]}' http://127.0.0.1:4566/_cloudemu/seed
  a() { aws --endpoint-url http://127.0.0.1:4566 "$@"; }
  a s3 mb s3://cli
  for f in f big; do a s3 cp /tmp/$f s3://cli/$f --no-progress; a s3 cp s3://cli/$f /tmp/$f.back --no-progress; cmp /tmp/$f /tmp/$f.back; done
  a s3 cp - s3://cli/stdin < /tmp/f; a s3 cp s3://cli/stdin /tmp/s.back --no-progress; cmp /tmp/f /tmp/s.back
  a s3api put-object --bucket cli --key crc --body /tmp/f --checksum-algorithm SHA256; a s3 cp s3://cli/crc /tmp/c.back --no-progress; cmp /tmp/f /tmp/c.back
  a s3api create-bucket --bucket old-eu --create-bucket-configuration LocationConstraint=EU
  a --region eu-west-1 s3api create-bucket --bucket old-eu2 --create-bucket-configuration LocationConstraint=EU
  a s3api get-bucket-location --bucket old-eu
  /tmp/v/bin/python - <<'PY'
import boto3,requests
s=requests.Session(); s.trust_env=False
c=boto3.client('s3',endpoint_url='http://127.0.0.1:4566')
p=c.generate_presigned_post('cli','post.txt'); print(sorted(p['fields']))
r=s.post(p['url'],data=p['fields'],files={'file':b'hello'}); print(r.status_code,r.text[:200])
assert r.status_code==204 and c.get_object(Bucket='cli',Key='post.txt')['Body'].read()==b'hello'
p['fields']['signature']='AAAA'; r=s.post(p['url'],data=p['fields'],files={'file':b'x'}); print('bad signature',r.status_code)
c.put_object(Bucket='cli',Key='b',Body=b'z'*200000); assert c.get_object(Bucket='cli',Key='b')['Body'].read()==b'z'*200000
PY
  echo "$mode OK"; kill $pid; wait $pid || true
done
