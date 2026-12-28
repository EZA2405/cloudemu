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
mkdir -p /tmp/net /tmp/lt
cat > /tmp/net/main.tf <<'TF'
locals { two = var.tag_value == "v2" }
resource "aws_vpc" "m" { cidr_block = "10.0.0.0/16" }
resource "aws_subnet" "a" {
  vpc_id            = aws_vpc.m.id
  cidr_block        = "10.0.1.0/24"
  availability_zone = "us-east-1a"
}
resource "aws_subnet" "b" {
  vpc_id            = aws_vpc.m.id
  cidr_block        = "10.0.2.0/24"
  availability_zone = "us-east-1b"
}
resource "aws_security_group" "in" {
  name   = "inline"
  vpc_id = aws_vpc.m.id
  dynamic "ingress" {
    for_each = local.two ? [22, 8080] : [22, 443, 80]
    content {
      from_port   = ingress.value
      to_port     = ingress.value
      protocol    = "tcp"
      cidr_blocks = local.two ? ["10.0.0.0/8"] : ["10.0.0.0/8", "192.168.0.0/16"]
      description = "p${ingress.value}"
    }
  }
  ingress {
    from_port = 0
    to_port   = 0
    protocol  = "-1"
    self      = true
  }
  ingress {
    from_port        = -1
    to_port          = -1
    protocol         = "icmpv6"
    ipv6_cidr_blocks = local.two ? ["2001:db8::/32"] : ["::/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
resource "aws_security_group" "ext" {
  name   = "ext"
  vpc_id = aws_vpc.m.id
}
resource "aws_security_group_rule" "old" {
  type              = "ingress"
  security_group_id = aws_security_group.ext.id
  from_port         = 53
  to_port           = 53
  protocol          = "17"
  cidr_blocks       = [local.two ? "10.1.0.0/16" : "10.2.0.0/16"]
}
resource "aws_security_group_rule" "src" {
  type                     = "egress"
  security_group_id        = aws_security_group.ext.id
  from_port                = 0
  to_port                  = 65535
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.in.id
}
resource "aws_vpc_security_group_ingress_rule" "n" {
  security_group_id = aws_security_group.ext.id
  cidr_ipv4         = "10.9.0.0/16"
  ip_protocol       = "tcp"
  from_port         = local.two ? 91 : 90
  to_port           = 95
  tags              = { v = var.tag_value }
}
resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.ext.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
resource "aws_network_interface" "e" {
  subnet_id       = aws_subnet.a.id
  security_groups = local.two ? [aws_security_group.ext.id] : [aws_security_group.in.id, aws_security_group.ext.id]
  tags            = { v = var.tag_value }
}
resource "aws_network_interface" "plain" { subnet_id = aws_subnet.a.id }
resource "aws_launch_template" "t" {
  name_prefix             = "nr-"
  image_id                = "ami-12345678"
  instance_type           = local.two ? "t3.small" : "t3.micro"
  disable_api_termination = local.two ? false : true
  update_default_version  = true

}
data "aws_launch_template" "byid" {
  id         = aws_launch_template.t.id
  depends_on = [aws_launch_template.t]
}
data "aws_vpcs" "wild" {
  filter {
    name   = "cidr"
    values = ["10.*"]
  }
  depends_on = [aws_vpc.m]
}
resource "aws_instance" "prot" {
  ami                     = "ami-12345678"
  instance_type           = "t3.micro"
  subnet_id               = aws_subnet.a.id
  vpc_security_group_ids  = [aws_security_group.in.id]
  disable_api_termination = local.two ? false : true
  tags                    = { v = var.tag_value }
}
resource "aws_lb" "l" {
  name               = "nr"
  load_balancer_type = "application"
  subnets            = [aws_subnet.a.id, aws_subnet.b.id]
  security_groups    = [aws_security_group.in.id]
}
resource "aws_lb_target_group" "g" {
  name     = "nr"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.m.id
}
resource "aws_lb_listener" "a" {
  load_balancer_arn = aws_lb.l.arn
  port              = local.two ? 82 : 80
  protocol          = "HTTP"
  tags              = { v = var.tag_value }
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.g.arn
  }
}
resource "aws_lb_listener" "b" {
  load_balancer_arn = aws_lb.l.arn
  port              = 81
  protocol          = "HTTP"
  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.g.arn
  }
}
TF
cat > /tmp/net/provider.tf <<'TF'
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
TF
cp /tmp/net/provider.tf /tmp/lt/
cat > /tmp/lt/main.tf <<'TF'
resource "aws_launch_template" "plain" {
  name          = "plain"
  image_id      = "ami-12345678"
  instance_type = "t3.micro"
}
resource "aws_launch_template" "tagged" {
  name_prefix            = "tagged-"
  image_id               = "ami-12345678"
  instance_type          = "t3.micro"
  update_default_version = true
  tags                   = { v = var.tag_value }
  tag_specifications {
    resource_type = "instance"
    tags          = { from = "template" }
  }
}
resource "aws_instance" "by_id" {
  launch_template {
    id      = aws_launch_template.plain.id
    version = "$Latest"
  }
}
resource "aws_instance" "by_name" {
  launch_template { name = aws_launch_template.tagged.name }
  tags = { v = var.tag_value }
}
TF
( rows /tmp/lt ); ( rows /tmp/net )
