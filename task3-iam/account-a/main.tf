# Account A: users, groups, roleA (admin except IAM) and roleB (can only assume roleC in Account B).
provider "aws" {
  region                      = var.region
  profile                     = var.aws_profile
  allowed_account_ids         = var.offline ? null : [var.account_a_id]
  skip_credentials_validation = var.offline
  skip_requesting_account_id  = var.offline
  skip_metadata_api_check     = var.offline

  endpoints {
    iam = var.aws_endpoint
    sts = var.aws_endpoint
  }
}

locals {
  group1_users   = ["engine", "ci"] # CLI / programmatic only
  group2_users   = ["alice", "bob"] # console + CLI
  account_a_arn  = "arn:aws:iam::${var.account_a_id}"
  roleA_arn      = "${local.account_a_arn}:role/roleA"
  roleB_arn      = "${local.account_a_arn}:role/roleB"
  roleC_arn      = "arn:aws:iam::${var.account_b_id}:role/roleC"
  users          = toset(concat(local.group1_users, local.group2_users))
  console_users  = toset(local.group2_users)
  user_arn_group = { for u in local.users : u => "${local.account_a_arn}:user/${u}" }
}

resource "aws_iam_user" "users" {
  # checkov:skip=CKV_AWS_273:The assignment explicitly requires IAM users (engine, ci, and two console users). NOTES.md explains what to do instead in production.
  for_each = local.users
  name     = each.key
}

# Only group2 users get a console password. engine and ci never do, so they cannot sign in to the console.
# NOTE: the generated initial password is stored (sensitive) in Terraform state; it is never output,
# and password_reset_required forces a change at first sign-in.
resource "aws_iam_user_login_profile" "console" {
  for_each                = local.console_users
  user                    = aws_iam_user.users[each.key].name
  password_reset_required = true
}

resource "aws_iam_group" "group1" {
  name = "group1"
}

resource "aws_iam_group" "group2" {
  name = "group2"
}

resource "aws_iam_group_membership" "group1" {
  name  = "group1-members"
  group = aws_iam_group.group1.name
  users = [for u in local.group1_users : aws_iam_user.users[u].name]
}

resource "aws_iam_group_membership" "group2" {
  name  = "group2-members"
  group = aws_iam_group.group2.name
  users = [for u in local.group2_users : aws_iam_user.users[u].name]
}

# group1 (programmatic): may only assume roleB. No other permissions.
resource "aws_iam_group_policy" "group1_assume_roleB" {
  name  = "assume-roleB"
  group = aws_iam_group.group1.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "sts:AssumeRole"
      Resource = local.roleB_arn
    }]
  })
}

# group2 (console + CLI): manage own credentials and MFA, and step into roleA when needed.
# MFA statements follow AWS's "manage your own MFA" pattern: the console asks the user for a free-form
# device name, so creating/deleting a virtual device must be allowed on mfa/*, not only mfa/<username>.
resource "aws_iam_group_policy" "group2_self_service" {
  # checkov:skip=CKV_AWS_286:Self-service is limited to the caller's own user and MFA device via ${aws:username}.
  # checkov:skip=CKV_AWS_287:Own-access-key management is intentional so group2 users can use the CLI.
  # checkov:skip=CKV_AWS_288:Same own-credentials statement; no data-read actions are granted.
  # checkov:skip=CKV_AWS_289:Same own-credentials statement; scoped to the caller.
  # checkov:skip=CKV_AWS_290:Same own-credentials statement; scoped to the caller.
  # checkov:skip=CKV_AWS_355:iam:ListVirtualMFADevices cannot be resource-scoped.
  name  = "self-service-and-assume-roleA"
  group = aws_iam_group.group2.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ManageOwnCredentials"
        Effect   = "Allow"
        Action   = ["iam:ChangePassword", "iam:GetUser", "iam:CreateAccessKey", "iam:DeleteAccessKey", "iam:ListAccessKeys", "iam:UpdateAccessKey"]
        Resource = "${local.account_a_arn}:user/$${aws:username}"
      },
      {
        Sid      = "ManageVirtualMfaDevices"
        Effect   = "Allow"
        Action   = ["iam:CreateVirtualMFADevice", "iam:DeleteVirtualMFADevice"]
        Resource = "${local.account_a_arn}:mfa/*"
      },
      {
        Sid      = "ManageOwnMfa"
        Effect   = "Allow"
        Action   = ["iam:EnableMFADevice", "iam:DeactivateMFADevice", "iam:ResyncMFADevice", "iam:GetMFADevice", "iam:ListMFADevices"]
        Resource = "${local.account_a_arn}:user/$${aws:username}"
      },
      {
        Sid      = "ListVirtualMfaDevices"
        Effect   = "Allow"
        Action   = ["iam:ListVirtualMFADevices"]
        Resource = "*"
      },
      {
        Sid      = "AssumeRoleA"
        Effect   = "Allow"
        Action   = "sts:AssumeRole"
        Resource = local.roleA_arn
      }
    ]
  })
}

# Deny everything except MFA setup and clean-up until the user has signed in with MFA.
resource "aws_iam_group_policy" "group2_mfa" {
  name  = "deny-without-mfa"
  group = aws_iam_group.group2.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "DenyAllExceptMfaSetupWithoutMfa"
      Effect = "Deny"
      NotAction = [
        "iam:ChangePassword", "iam:GetUser", "iam:CreateVirtualMFADevice", "iam:DeleteVirtualMFADevice",
        "iam:EnableMFADevice", "iam:GetMFADevice", "iam:ListMFADevices", "iam:ListVirtualMFADevices",
        "iam:ResyncMFADevice", "sts:GetSessionToken"
      ]
      Resource  = "*"
      Condition = { BoolIfExists = { "aws:MultiFactorAuthPresent" = "false" } }
    }]
  })
}

# roleA: administrative access to every AWS service except IAM. Only MFA-authenticated group2 users may assume it.
resource "aws_iam_role" "roleA" {
  name = "roleA"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = [for u in local.group2_users : local.user_arn_group[u]] }
      Condition = { Bool = { "aws:MultiFactorAuthPresent" = "true" } }
    }]
  })
  depends_on = [aws_iam_user.users]
}

resource "aws_iam_role_policy" "roleA" {
  # checkov:skip=CKV_AWS_286:The assignment defines roleA as administrative access to all services except IAM (Allow NotAction iam:*).
  # checkov:skip=CKV_AWS_287:Same: requested admin-except-IAM scope.
  # checkov:skip=CKV_AWS_288:Same: requested admin-except-IAM scope.
  # checkov:skip=CKV_AWS_289:Same: requested admin-except-IAM scope.
  # checkov:skip=CKV_AWS_290:Same: requested admin-except-IAM scope.
  # checkov:skip=CKV_AWS_355:Same: requested admin-except-IAM scope.
  name = "admin-except-iam"
  role = aws_iam_role.roleA.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      NotAction = ["iam:*"]
      Resource  = "*"
    }]
  })
}

# roleB: assumable only by the two programmatic users; its single permission is to assume roleC in Account B.
resource "aws_iam_role" "roleB" {
  name = "roleB"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = [for u in local.group1_users : local.user_arn_group[u]] }
    }]
  })
  depends_on = [aws_iam_user.users]
}

resource "aws_iam_role_policy" "roleB" {
  name = "assume-roleC-only"
  role = aws_iam_role.roleB.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "sts:AssumeRole"
      Resource = local.roleC_arn
    }]
  })
}
