set +e
ROOT=$PWD; W=$(mktemp -d); FAILS=0
export AWS_EC2_METADATA_DISABLED=true AWS_PAGER="" CLOUDSDK_CONFIG=$W/gcloud CLOUDSDK_CORE_DISABLE_PROMPTS=1 KUBECONFIG=$W/kubeconfig CHECKPOINT_DISABLE=1
export AWS_CONFIG_FILE=$W/none AWS_SHARED_CREDENTIALS_FILE=$W/none
# snip FILE LINE: the fenced block that starts at LINE, as a reader copies it
snip() { awk -v n="$2" 'NR==n{on=1;next} on&&/^ *```/{exit} on{print}' "$ROOT/$1"; }
# run LABEL FILE: run a block with bash -e, show the end of its output
run() { local o=$W/out rc; ( cd "${DIR:-$W}" && timeout "${T:-120}" bash -eo pipefail "$2" ) > "$o" 2>&1 < /dev/null; rc=$?
  if [ $rc = "${WANT:-0}" ]; then echo "ok    $1"; else echo "BAD($rc) $1"; FAILS=$((FAILS+1)); fi; tail -n "${N:-4}" "$o" | cut -c1-260 | sed 's/^/      | /'; return $rc; }
# t FILE LINE [sed]: run a documented block, placeholders filled in by sed
t() { snip "$1" "$2" | sed -E "${3:-;}" > "$W/s.sh"; [ -s "$W/s.sh" ] || { echo "BAD empty block $1:$2"; FAILS=$((FAILS+1)); return; }; run "$1:$2" "$W/s.sh"; }
c() { printf '%s\n' "$1" > "$W/c.sh"; run "$1" "$W/c.sh"; }
off() { export HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9 NO_PROXY=127.0.0.1,localhost,.localhost no_proxy=127.0.0.1,localhost,.localhost; }
on() { unset HTTPS_PROXY HTTP_PROXY https_proxy http_proxy; }
up() { ( cd "${DIR:-$W}" && exec "$@" ) > "$W/serve.log" 2>&1 & SP=$!; for _ in $(seq 100); do curl -s -o /dev/null "http://127.0.0.1:${PT:-4566}/_cloudemu/health" && return; sleep .3; done; echo "BAD server did not start: $*"; tail -5 "$W/serve.log"; FAILS=$((FAILS+1)); }
down() { kill -INT $SP; wait $SP 2>/dev/null; }
end() { echo "FAILS=$FAILS"; exit $((FAILS>0)); }
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_REGION=us-east-1
# needs: opentofu (terraform)
go build -o /tmp/cloudemu ./cmd/cloudemu; sudo ln -sf /tmp/cloudemu /usr/local/bin/cloudemu
command -v terraform >/dev/null || sudo ln -sf "$(command -v tofu)" /usr/local/bin/terraform
export TF_IN_AUTOMATION=1 TF_CLI_ARGS="-no-color" TF_CLI_ARGS_apply="-auto-approve -no-color" TF_CLI_ARGS_destroy="-auto-approve -no-color" TF_PLUGIN_CACHE_DIR=$W/pc; mkdir $W/pc
DIR=$ROOT; snip docs/terraform.md 15 | sed 's/^ln/sudo ln/' > $W/s.sh; run docs/terraform.md:15 $W/s.sh; unset DIR
# tf NAME CMD: init with the network, then apply, plan, destroy with a dead proxy
tf() { on; DIR=$W/$1 T=400 N=3 c "$2 init >/dev/null"; off; DIR=$W/$1 T=400 N=9 c "$2 apply && $2 plan -detailed-exitcode | tail -3 && ${3:-$2 destroy}"; }
up cloudemu serve
echo "## AWS, cloudemu-tf"
mkdir $W/a1; { snip docs/terraform.md 28; cat <<X
resource "aws_s3_bucket" "b" { 
  bucket = "photos"
  tags = { a = "b" }
}
resource "aws_dynamodb_table" "t" {
  name = "t"
  billing_mode = "PAY_PER_REQUEST"
  hash_key = "id"
  attribute {
    name = "id"
    type = "S"
  }
}
X
} > $W/a1/main.tf; tf a1 cloudemu-tf
echo "## known limits: S3 configuration resources, security group in use"
mkdir $W/a2; cat > $W/a2/main.tf <<'X'
provider "aws" {}
resource "aws_s3_bucket" "b" { bucket = "cfg" }
resource "aws_s3_bucket_public_access_block" "b" {
  bucket = aws_s3_bucket.b.id
  block_public_acls = true
  block_public_policy = false
}
resource "aws_s3_bucket_policy" "b" {
  bucket = aws_s3_bucket.b.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { AWS = "arn:aws:iam::000000000000:root" }, Action = "s3:GetObject", Resource = "${aws_s3_bucket.b.arn}/*" }] })
}
resource "aws_s3_bucket_cors_configuration" "b" {
  bucket = aws_s3_bucket.b.id
  cors_rule {
    allowed_methods = ["GET"]
    allowed_origins = ["*"]
  }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "b" {
  bucket = aws_s3_bucket.b.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "aws:kms" }
  }
}
resource "aws_s3_bucket_lifecycle_configuration" "b" {
  bucket = aws_s3_bucket.b.id
  rule {
    id = "x"
    status = "Enabled"
    filter {}
    expiration { days = 3 }
  }
}
resource "aws_vpc" "v" { cidr_block = "10.0.0.0/16" }
resource "aws_subnet" "s" {
  vpc_id = aws_vpc.v.id
  cidr_block = "10.0.1.0/24"
}
resource "aws_security_group" "g" { vpc_id = aws_vpc.v.id }
resource "aws_network_interface" "n" {
  subnet_id = aws_subnet.s.id
  security_groups = [aws_security_group.g.id]
}
X
tf a2 cloudemu-tf 'aws --endpoint-url http://127.0.0.1:4566 s3api get-bucket-policy --bucket cfg --query Policy; ! aws --endpoint-url http://127.0.0.1:4566 ec2 delete-security-group --group-id $(aws --endpoint-url http://127.0.0.1:4566 ec2 describe-security-groups --filters Name=group-name,Values=terraform-* --query "SecurityGroups[0].GroupId" --output text); cloudemu-tf destroy | tail -2'
echo "## AWS, by hand"
mkdir $W/a3; { snip docs/terraform.md 40; echo 'resource "aws_s3_bucket" "b" { bucket = "hand" }
resource "aws_iam_role" "r" {
  name = "r"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }] })
}'; } > $W/a3/main.tf; tf a3 terraform
down
echo "## Google"
up $(snip docs/terraform.md 83)
mkdir $W/g1; { snip docs/terraform.md 69; echo 'resource "google_storage_bucket" "b" {
  name = "gb"
  location = "US"
}
resource "google_pubsub_topic" "t" { name = "t" }
resource "google_compute_network" "n" { name = "n" }'; } > $W/g1/main.tf; tf g1 terraform
mkdir $W/g2; snip docs/terraform.md 89 > $W/g2/main.tf; tf g2 terraform
mkdir $W/g3; { snip docs/terraform.md 178 | sed 's/^provider "google" {/&\n  project = "my-project"\n  region = "us-central1"\n  access_token = "test"\n  compute_custom_endpoint = "http:\/\/localhost:4569\/compute\/v1\/"/'; echo 'resource "google_redis_instance" "r" {
  name = "r"
  memory_size_gb = 1
}
resource "google_filestore_instance" "f" {
  name = "f"
  tier = "BASIC_HDD"
  location = "us-central1-b"
  file_shares {
    capacity_gb = 1024
    name = "s"
  }
  networks {
    network = "default"
    modes = ["MODE_IPV4"]
  }
}
resource "google_container_cluster" "c" {
  name = "c"
  location = "us-central1"
  initial_node_count = 1
  deletion_protection = false
}'; } > $W/g3/main.tf; tf g3 terraform
down
echo "## Azure"
mkdir $W/z; snip docs/terraform.md 117 | sed '/cloudemu serve/d' > $W/s.sh; DIR=$W/z run "terraform.md:117 openssl" $W/s.sh
PT=4568; ( cd $W/z && exec $(snip docs/terraform.md 117 | grep 'cloudemu serve') ) > $W/serve.log 2>&1 & SP=$!; sleep 6
{ snip docs/terraform.md 138; echo 'resource "azurerm_resource_group" "g" {
  name = "g"
  location = "eastus"
}
resource "azurerm_virtual_network" "v" {
  name = "v"
  location = "eastus"
  resource_group_name = azurerm_resource_group.g.name
  address_space = ["10.0.0.0/16"]
}'; } > $W/z/main.tf
( cd $W/z && snip docs/terraform.md 128 ) > $W/env.sh; cd $W/z; on; DIR=$W/z c 'terraform init >/dev/null'; off; . $W/env.sh; cd $ROOT; DIR=$W/z T=400 N=9 c 'terraform apply && terraform plan -detailed-exitcode | tail -3 && terraform destroy'
kill -INT $SP
unset SSL_CERT_FILE; on; unset ${!ARM_@} TF_CLI_ARGS TF_CLI_ARGS_apply TF_CLI_ARGS_destroy
echo "## contrib and CONTRIBUTING"
export BIN=/tmp/cloudemu
snip CONTRIBUTING.md 70 > $W/s.sh; T=2400 N=6 DIR=$ROOT run CONTRIBUTING:70 $W/s.sh
end
