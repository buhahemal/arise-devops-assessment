output "roleB_arn" {
  description = "ARN that Account B's roleC must trust."
  value       = aws_iam_role.roleB.arn
}

output "roleA_arn" {
  value = aws_iam_role.roleA.arn
}
