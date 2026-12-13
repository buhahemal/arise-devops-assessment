# Fixed version of the snippet. See NOTES.md (Task 5) for the two bugs.
provider "aws" {
  region                      = "ap-south-1"
  skip_credentials_validation = var.offline
  skip_requesting_account_id  = var.offline
  skip_metadata_api_check     = var.offline
}

locals {
  roleB_arn  = "arn:aws:iam::${var.account_a_id}:role/roleB" # FIX 1: roleB is a role, not a user
  bucket_arn = "arn:aws:s3:::${var.bucket_name}"
}

data "aws_iam_policy_document" "roleC_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [local.roleB_arn]
    }
  }
}

resource "aws_iam_role" "roleC" {
  name               = "roleC"
  assume_role_policy = data.aws_iam_policy_document.roleC_trust.json
}

resource "aws_iam_role_policy" "roleC_s3" {
  name = "roleC-s3-access"
  role = aws_iam_role.roleC.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "s3:*"
      # FIX 2: the one named bucket and its objects, not every bucket in the account
      Resource = [local.bucket_arn, "${local.bucket_arn}/*"]
    }]
  })
}
