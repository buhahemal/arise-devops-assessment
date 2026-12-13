mock_provider "aws" {}

variables {
  account_a_id = "000000000000"
  account_b_id = "111111111111"
}

run "group1_members_programmatic_only" {
  command = apply
  assert {
    condition     = toset(aws_iam_group_membership.group1.users) == toset(["engine", "ci"])
    error_message = "group1 members must be engine and ci"
  }
  assert {
    condition     = length(aws_iam_user_login_profile.console) == 2 && !contains(keys(aws_iam_user_login_profile.console), "engine") && !contains(keys(aws_iam_user_login_profile.console), "ci")
    error_message = "engine and ci must have no console login profile"
  }
}

run "group2_members_console_users" {
  command = apply
  assert {
    condition     = toset(aws_iam_group_membership.group2.users) == toset(["alice", "bob"])
    error_message = "group2 members must be alice and bob"
  }
  assert {
    condition     = contains(keys(aws_iam_user_login_profile.console), "alice") && contains(keys(aws_iam_user_login_profile.console), "bob")
    error_message = "alice and bob need console login"
  }
}

run "roleA_admin_except_iam" {
  command = apply
  assert {
    condition     = jsondecode(aws_iam_role_policy.roleA.policy).Statement[0].Effect == "Allow" && contains(jsondecode(aws_iam_role_policy.roleA.policy).Statement[0].NotAction, "iam:*") && jsondecode(aws_iam_role_policy.roleA.policy).Statement[0].Resource == "*"
    error_message = "roleA must be Allow NotAction iam:* on *"
  }
}

run "roleA_trust_requires_mfa_and_group2_users" {
  command = apply
  assert {
    condition     = strcontains(aws_iam_role.roleA.assume_role_policy, "aws:MultiFactorAuthPresent") && strcontains(aws_iam_role.roleA.assume_role_policy, ":user/alice") && strcontains(aws_iam_role.roleA.assume_role_policy, ":user/bob")
    error_message = "roleA trust: alice and bob with MFA"
  }
}

run "roleB_only_assumes_roleC" {
  command = apply
  assert {
    condition     = length(jsondecode(aws_iam_role_policy.roleB.policy).Statement) == 1 && jsondecode(aws_iam_role_policy.roleB.policy).Statement[0].Action == "sts:AssumeRole" && jsondecode(aws_iam_role_policy.roleB.policy).Statement[0].Resource == "arn:aws:iam::111111111111:role/roleC"
    error_message = "roleB's only permission is sts:AssumeRole on roleC in account B"
  }
}

run "roleB_trusts_only_engine_and_ci" {
  command = apply
  assert {
    condition     = strcontains(aws_iam_role.roleB.assume_role_policy, ":user/engine") && strcontains(aws_iam_role.roleB.assume_role_policy, ":user/ci") && !strcontains(aws_iam_role.roleB.assume_role_policy, ":root")
    error_message = "roleB trust must name engine and ci, not the account root"
  }
}

run "group1_may_assume_roleB" {
  command = apply
  assert {
    condition     = jsondecode(aws_iam_group_policy.group1_assume_roleB.policy).Statement[0].Resource == "arn:aws:iam::000000000000:role/roleB"
    error_message = "group1 may assume roleB"
  }
}

run "group2_requires_mfa" {
  command = apply
  assert {
    condition     = strcontains(aws_iam_group_policy.group2_mfa.policy, "aws:MultiFactorAuthPresent") && strcontains(aws_iam_group_policy.group2_mfa.policy, "Deny")
    error_message = "group2 must be denied everything except MFA setup without MFA"
  }
}

run "rejects_short_account_id" {
  command = plan
  variables {
    account_a_id = "12345"
  }
  expect_failures = [var.account_a_id]
}
