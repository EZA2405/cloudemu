set -e
go build -o /tmp/cloudemu ./cmd/cloudemu
/tmp/cloudemu serve > /tmp/serve.log 2>&1 & 
sleep 4
export TF_IN_AUTOMATION=1 AWS_EC2_METADATA_DISABLED=true
rows() { # rows <dir>
  cd $1; export TF_VAR_endpoint=http://127.0.0.1:4566
  tofu init -input=false > init.log
  for v in v1 v2; do
    export TF_VAR_tag_value=$v
    tofu apply -auto-approve -input=false -no-color > apply.log 2>&1 || { tail -40 apply.log; exit 1; }
    tail -2 apply.log | head -1; rc=0
    tofu plan -detailed-exitcode -input=false -no-color > plan.log 2>&1 || rc=$?
    echo "$1 $v plan exit $rc"; [ $rc = 0 ] || { cat plan.log | head -60; exit 1; }
  done
  tofu destroy -auto-approve -input=false -no-color | tail -2
}
mkdir -p /tmp/reg
cat > /tmp/reg/main.tf <<'TF'
resource "aws_s3_bucket" "us" {
  bucket = "nreview-us"
  tags   = { v = var.tag_value }
}
resource "aws_s3_bucket" "eu" {
  provider = aws.eu
  bucket   = "nreview-eu"
  tags     = { v = var.tag_value }
}
resource "aws_s3_bucket" "named" {
  provider = aws.eu
  bucket   = "organization"
}
resource "aws_s3_bucket_versioning" "us" {
  bucket = aws_s3_bucket.us.id
  versioning_configuration { status = "Enabled" }
}
resource "aws_s3_bucket_versioning" "eu" {
  provider = aws.eu
  bucket   = aws_s3_bucket.eu.id
  versioning_configuration { status = "Enabled" }
}
resource "aws_s3_object" "eu" {
  provider = aws.eu
  bucket   = aws_s3_bucket.eu.id
  key      = "a/b"
  content  = var.tag_value
  tags     = { v = var.tag_value }
}
resource "aws_s3_object" "us" {
  bucket  = aws_s3_bucket.us.id
  key     = "a/b"
  content = "same"
  tags    = { v = var.tag_value }
}
resource "aws_iam_role" "rep" {
  name               = "nreview-rep"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "s3.amazonaws.com" } }] })
}
resource "aws_s3_bucket_replication_configuration" "r" {
  depends_on = [aws_s3_bucket_versioning.us, aws_s3_bucket_versioning.eu]
  role       = aws_iam_role.rep.arn
  bucket     = aws_s3_bucket.us.id
  rule {
    id     = "x"
    status = "Enabled"
    destination { bucket = aws_s3_bucket.eu.arn }
  }
}
data "aws_s3_bucket" "seen_from_us" {
  bucket = aws_s3_bucket.us.id
}
output "eu_region" { value = aws_s3_bucket.eu.region }
TF
cat > /tmp/reg/provider.tf <<'TF'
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
provider "aws" {
  alias = "eu"
  access_key                  = "test"
  secret_key                  = "test"
  region                      = "eu-west-1"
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
TF
( rows /tmp/reg )
