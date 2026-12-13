mock_provider "aws" {}

variables {
  state_bucket_name = "arise-demo-tfstate"
  lock_table_name   = "arise-demo-tflock"
}

run "lock_table_shape" {
  command = apply
  assert {
    condition     = aws_dynamodb_table.lock.hash_key == "LockID" && aws_dynamodb_table.lock.billing_mode == "PAY_PER_REQUEST"
    error_message = "lock table needs hash key LockID and on-demand billing"
  }
  assert {
    condition     = one([for a in aws_dynamodb_table.lock.attribute : a.name]) == "LockID" && one([for a in aws_dynamodb_table.lock.attribute : a.type]) == "S"
    error_message = "LockID must be a string attribute"
  }
}

run "bucket_hardening" {
  command = apply
  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "state bucket must be versioned"
  }
  assert {
    condition     = aws_s3_bucket_public_access_block.state.block_public_acls && aws_s3_bucket_public_access_block.state.block_public_policy && aws_s3_bucket_public_access_block.state.ignore_public_acls && aws_s3_bucket_public_access_block.state.restrict_public_buckets
    error_message = "all four public access blocks must be on"
  }
  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "state bucket must be encrypted"
  }
}

run "tls_only_policy" {
  command = apply
  assert {
    condition     = strcontains(aws_s3_bucket_policy.state.policy, "aws:SecureTransport")
    error_message = "bucket policy must deny non-TLS access"
  }
}
