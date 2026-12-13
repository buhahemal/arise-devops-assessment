#!/usr/bin/env bash
# Layer 3 evidence: group2 has AdministratorAccess, gated by the MFA deny. Uses iam:SimulatePrincipalPolicy
# (which evaluates the explicit Deny and the context key aws:MultiFactorAuthPresent). env: A_PROFILE A_ID
set -uo pipefail; : "${A_PROFILE:?}" "${A_ID:?}"
a() { aws --profile "$A_PROFILE" --region ap-south-1 "$@"; }
sim() { local user=$1 act=$2 mfa=$3; local ctx=(); [ "$mfa" != none ] && ctx=(--context-entries "ContextKeyName=aws:MultiFactorAuthPresent,ContextKeyValues=$mfa,ContextKeyType=boolean")
  printf "  %-6s %-30s MFA=%-5s -> %s\n" "$user" "$act" "$mfa" "$(a iam simulate-principal-policy --policy-source-arn arn:aws:iam::$A_ID:user/$user --action-names $act "${ctx[@]}" --query 'EvaluationResults[0].EvalDecision' --output text)"; }
{
echo "## group2 attachments (live)"; a iam list-attached-group-policies --group-name group2 --query 'AttachedPolicies[].PolicyName' --output text | sed 's/^/  attached: /'
echo "## alice (group2): admin only in an MFA session"
sim alice ec2:DescribeInstances none
sim alice ec2:DescribeInstances true
sim alice iam:CreateUser none
sim alice iam:CreateUser true
sim alice s3:ListAllMyBuckets true
echo "## alice can still set up MFA before she has it"
sim alice iam:CreateVirtualMFADevice none
sim alice iam:EnableMFADevice none
sim alice iam:ChangePassword none
echo "## group1 (engine) has no admin power"
sim engine ec2:DescribeInstances true
sim engine iam:CreateUser true
sim engine sts:AssumeRole none
} 2>&1 | sed -E "s/$A_ID/<ACCOUNT-A>/g"
