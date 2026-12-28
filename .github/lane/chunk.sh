set +e
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_PAGER= AWS_EC2_METADATA_DISABLED=true AWS_ENDPOINT_URL=http://127.0.0.1:4566
go build -o /tmp/new ./cmd/cloudemu || exit 1
git worktree add -q /tmp/oldtree origin/development && (cd /tmp/oldtree && go build -o /tmp/old ./cmd/cloudemu)
python3 -m venv /tmp/v && /tmp/v/bin/pip -q install boto3
aws --version; echo hi > /tmp/f
for b in old new; do echo "== $b"; /tmp/$b serve >/tmp/log 2>&1 & P=$!
for i in $(seq 40); do curl -s -o /dev/null http://127.0.0.1:4566/_cloudemu/health && break; sleep 0.5; done
aws s3 mb s3://posts; aws s3 cp /tmp/f s3://posts/cp --no-progress; aws s3api put-object --bucket posts --key put --body /tmp/f --query ETag
/tmp/v/bin/python -c "
import boto3
c=boto3.client('s3'); c.upload_file('/tmp/f','posts','up'); c.put_object(Bucket='posts',Key='po',Body=b'hi\n')
for k in ('cp','put','up','po'): print(k, c.get_object(Bucket='posts',Key=k)['Body'].read())"
kill $P; wait $P 2>/dev/null; done
true
