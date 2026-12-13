# Account B: a single bucket and roleC, assumable only by roleB from Account A.
# Apply Account A first: IAM rejects a trust-policy principal that does not exist yet.
provider "aws" {
  region                      = var.region
  profile                     = var.aws_profile
  allowed_account_ids         = var.offline ? null : [var.account_b_id]
  skip_credentials_validation = var.offline
  skip_requesting_account_id  = var.offline
  skip_metadata_api_check     = var.offline
  s3_use_path_style           = var.aws_endpoint != null

  endpoints {
    iam = var.aws_endpoint
    sts = var.aws_endpoint
    s3  = var.aws_endpoint
  }
}

locals {
  roleB_arn  = "arn:aws:iam::${var.account_a_id}:role/roleB"
  bucket_arn = "arn:aws:s3:::${var.bucket_name}"
}

resource "aws_s3_bucket" "shared" {
  bucket = var.bucket_name
}

resource "aws_s3_bucket_public_access_block" "shared" {
  bucket                  = aws_s3_bucket.shared.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Trust exactly roleB's ARN, not Account A's root: only that one role can ever assume roleC.
resource "aws_iam_role" "roleC" {
  name = "roleC"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = local.roleB_arn }
    }]
  })
}

# Full S3 access, but only to the one named bucket and its objects.
resource "aws_iam_role_policy" "roleC_s3" {
  name = "roleC-s3-one-bucket"
  role = aws_iam_role.roleC.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "s3:*"
      Resource = [local.bucket_arn, "${local.bucket_arn}/*"]
    }]
  })
}
