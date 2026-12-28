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
