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
