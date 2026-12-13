provider "aws" {
  region                      = var.region
  profile                     = var.aws_profile
  allowed_account_ids         = var.offline ? null : [var.account_id]
  skip_credentials_validation = var.offline
  skip_requesting_account_id  = var.offline
  skip_metadata_api_check     = var.offline
}

# Inline policy on the ci user created in task3-iam/account-a.
# The same JSON is committed, rendered with the placeholder values, in rendered/ci-policy.json.
resource "aws_iam_user_policy" "ci" {
  # checkov:skip=CKV_AWS_40:The assignment asks for a policy for the ci user itself; in production CI would use a role via OIDC.
  name = "ci-least-privilege"
  user = "ci"
  policy = jsonencode(jsondecode(templatefile("${path.module}/ci-policy.json.tftpl", {
    region          = var.region
    account_id      = var.account_id
    ecr_repo        = var.ecr_repo
    ecs_cluster     = var.ecs_cluster
    ecs_service     = var.ecs_service
    artifact_bucket = var.artifact_bucket
    task_role_arns  = var.task_role_arns
  })))
}
