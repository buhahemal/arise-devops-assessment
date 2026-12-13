mock_provider "aws" {}

variables {
  account_a_id = "000000000000"
  account_b_id = "111111111111"
  bucket_name  = "arise-demo-shared-bucket"
}

run "roleC_trusts_exactly_roleB" {
  command = apply
  assert {
    condition     = jsondecode(aws_iam_role.roleC.assume_role_policy).Statement[0].Principal.AWS == "arn:aws:iam::000000000000:role/roleB"
    error_message = "roleC must trust exactly arn:aws:iam::<A>:role/roleB"
  }
  assert {
    condition     = !strcontains(aws_iam_role.roleC.assume_role_policy, ":root")
    error_message = "roleC must never trust the account root"
  }
}

run "roleC_s3_scoped_to_one_bucket" {
  command = apply
  assert {
    condition     = toset(jsondecode(aws_iam_role_policy.roleC_s3.policy).Statement[0].Resource) == toset(["arn:aws:s3:::arise-demo-shared-bucket", "arn:aws:s3:::arise-demo-shared-bucket/*"])
    error_message = "roleC S3 access must be limited to the bucket and its objects"
  }
  assert {
    condition     = !contains(jsondecode(aws_iam_role_policy.roleC_s3.policy).Statement[0].Resource, "*")
    error_message = "no wildcard resource"
  }
}

run "rejects_short_account_id" {
  command = plan
  variables {
    account_b_id = "abc"
  }
  expect_failures = [var.account_b_id]
}
