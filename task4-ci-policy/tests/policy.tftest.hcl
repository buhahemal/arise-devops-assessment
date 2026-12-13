mock_provider "aws" {}

run "no_wildcard_actions" {
  command = apply
  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_user_policy.ci.policy).Statement :
      [for a in flatten([s.Action]) : !strcontains(a, "*")]
    ]))
    error_message = "no action may be * or service:*"
  }
}

run "star_resource_only_for_unscopable_actions" {
  command = apply
  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_user_policy.ci.policy).Statement :
      [for a in flatten([s.Action]) :
      contains(["ecr:GetAuthorizationToken", "ecs:RegisterTaskDefinition", "ecs:DescribeTaskDefinition"], a)]
      if contains(flatten([s.Resource]), "*")
    ]))
    error_message = "only actions that cannot be resource-scoped may use Resource *"
  }
}

run "s3_is_read_only" {
  command = apply
  assert {
    condition = alltrue(flatten([
      for s in jsondecode(aws_iam_user_policy.ci.policy).Statement :
      [for a in flatten([s.Action]) : !startswith(a, "s3:") || contains(["s3:GetObject", "s3:ListBucket", "s3:GetBucketLocation"], a)]
    ]))
    error_message = "S3 access must be read-only"
  }
}

run "ecr_push_scoped_to_one_repo" {
  command = apply
  assert {
    condition = length([
      for s in jsondecode(aws_iam_user_policy.ci.policy).Statement : s
      if s.Sid == "EcrPushToOneRepo" && s.Resource == "arn:aws:ecr:ap-south-1:000000000000:repository/app"
    ]) == 1
    error_message = "ECR push must be scoped to the single repository ARN"
  }
}

run "ecs_update_scoped_to_one_service" {
  command = apply
  assert {
    condition = length([
      for s in jsondecode(aws_iam_user_policy.ci.policy).Statement : s
      if s.Sid == "EcsDeployOneService" && s.Resource == "arn:aws:ecs:ap-south-1:000000000000:service/prod/app-svc"
    ]) == 1
    error_message = "ECS deploy must be scoped to the single service ARN"
  }
}

run "passrole_is_conditioned" {
  command = apply
  assert {
    condition = length([
      for s in jsondecode(aws_iam_user_policy.ci.policy).Statement : s
      if s.Sid == "PassTaskRolesToEcsOnly" && s.Condition.StringEquals["iam:PassedToService"] == "ecs-tasks.amazonaws.com"
    ]) == 1
    error_message = "iam:PassRole must be limited to ecs-tasks and named roles"
  }
}

run "artifact_bucket_read" {
  command = apply
  assert {
    condition = length([
      for s in jsondecode(aws_iam_user_policy.ci.policy).Statement : s
      if s.Sid == "ReadArtifactObjects" && s.Resource == "arn:aws:s3:::build-artifacts/*" && s.Action == "s3:GetObject"
    ]) == 1
    error_message = "artifact objects: GetObject only"
  }
}
