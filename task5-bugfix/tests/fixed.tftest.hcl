mock_provider "aws" {
  # The mock invents a non-JSON value for the data source's computed `json`; give it a valid
  # document so the role resource accepts it. The assertions inspect the configured arguments.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  account_a_id = "000000000000"
  bucket_name  = "arise-demo-shared-bucket"
}

run "trust_principal_is_the_role_not_a_user" {
  command = apply
  assert {
    condition     = contains(one(one(data.aws_iam_policy_document.roleC_trust.statement).principals).identifiers, "arn:aws:iam::000000000000:role/roleB")
    error_message = "trust must name role/roleB"
  }
  assert {
    condition     = !anytrue([for i in one(one(data.aws_iam_policy_document.roleC_trust.statement).principals).identifiers : strcontains(i, ":user/")])
    error_message = "a user ARN can never match a role session"
  }
}

run "s3_policy_limited_to_the_one_bucket" {
  command = apply
  assert {
    condition     = toset(jsondecode(aws_iam_role_policy.roleC_s3.policy).Statement[0].Resource) == toset(["arn:aws:s3:::arise-demo-shared-bucket", "arn:aws:s3:::arise-demo-shared-bucket/*"])
    error_message = "permissions must cover only the bucket and its objects"
  }
}
