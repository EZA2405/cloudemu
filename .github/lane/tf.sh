set -euo pipefail
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_EC2_METADATA_DISABLED=true
D=$(mktemp -d); go build -o $D/ce ./cmd/cloudemu
$D/ce serve --providers aws --aws-port 64715 --k8s-port 64735 > $D/log 2>&1 & P=$!
trap "kill $P" EXIT
for i in $(seq 60); do curl -s -o /dev/null http://127.0.0.1:64715/_cloudemu/health && break; sleep 0.5; done
mkdir $D/tf
cat > $D/tf/provider.tf <<'EOF1'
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
EOF1
cat > $D/tf/main.tf <<'EOF1'
resource "aws_launch_template" "vol" {
  name                   = "vol"
  image_id               = "ami-12345678"
  instance_type          = "t3.small"
  update_default_version = true
  tag_specifications {
    resource_type = "instance"
    tags          = { a = "1" }
  }
  tag_specifications {
    resource_type = "volume"
    tags          = { a = var.tag_value }
  }
}
resource "aws_instance" "a" {
  launch_template {
    id      = aws_launch_template.vol.id
    version = aws_launch_template.vol.latest_version
  }
  tags = { a = "1" }
}
data "aws_ebs_volumes" "a" {
  filter {
    name   = "attachment.instance-id"
    values = [aws_instance.a.id]
  }
  tags = { a = var.tag_value }
}
output "tagged_volumes" { value = length(data.aws_ebs_volumes.a.ids) }
EOF1
cd $D/tf; export TF_VAR_endpoint=http://127.0.0.1:64715 TF_VAR_tag_value=v1
tofu init -no-color >/dev/null
echo "== apply"; tofu apply -auto-approve -no-color | tail -5
test "$(tofu output -raw tagged_volumes)" = 1
echo "== plan 1"; tofu plan -detailed-exitcode -no-color | tail -40
export TF_VAR_tag_value=v2
echo "== update"; tofu apply -auto-approve -no-color | grep -E '^ +[#~+-]|Apply|Error'
test "$(tofu output -raw tagged_volumes)" = 1
echo "== plan 2"; tofu plan -detailed-exitcode -no-color | tail -40
tofu show -no-color | grep -A6 tag_specifications
echo "== destroy"; tofu destroy -auto-approve -no-color | tail -2
