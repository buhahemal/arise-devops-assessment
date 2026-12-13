#!/usr/bin/env bash
# Layer 3 evidence for Task 4: simulate the LIVE ci user's effective permissions and compare with expectations,
# then run the policy through AWS IAM Access Analyzer. env: A_PROFILE A_ID
set -uo pipefail
: "${A_PROFILE:?}" "${A_ID:?}"
R=ap-south-1; a() { aws --profile "$A_PROFILE" --region $R "$@"; }
CI="arn:aws:iam::$A_ID:user/ci"; fail=0
REPO="arn:aws:ecr:$R:$A_ID:repository/app"; OTHERREPO="arn:aws:ecr:$R:$A_ID:repository/other"
SVC="arn:aws:ecs:$R:$A_ID:service/prod/app-svc"; OTHERSVC="arn:aws:ecs:$R:$A_ID:service/prod/other-svc"
ROLE="arn:aws:iam::$A_ID:role/app-task-role"; OTHERROLE="arn:aws:iam::$A_ID:role/some-admin-role"
sim() { # expected action resource [passedToService]
  local exp=$1 act=$2 res=$3 svc=${4:-}; local ctx=()
  [ -n "$svc" ] && ctx=(--context-entries "ContextKeyName=iam:PassedToService,ContextKeyValues=$svc,ContextKeyType=string")
  local d; d=$(a iam simulate-principal-policy --policy-source-arn "$CI" --action-names "$act" --resource-arns "$res" "${ctx[@]}" --query 'EvaluationResults[0].EvalDecision' --output text 2>&1)
  local got=allowed; [ "$d" != allowed ] && got=denied
  if [ "$got" = "$exp" ]; then echo "  [PASS] $exp: $act ${svc:+(PassedToService=$svc) }on ${res##*:}" ; else echo "  [FAIL] expected $exp but got $d: $act on $res"; fail=1; fi
}
{
echo "## ci user, live policy simulation (allowed = needed for the three jobs)"
sim allowed ecr:GetAuthorizationToken '*'
for x in BatchCheckLayerAvailability InitiateLayerUpload UploadLayerPart CompleteLayerUpload PutImage; do sim allowed ecr:$x "$REPO"; done
sim allowed ecs:RegisterTaskDefinition '*'
sim allowed ecs:UpdateService "$SVC"
sim allowed ecs:DescribeServices "$SVC"
sim allowed iam:PassRole "$ROLE" ecs-tasks.amazonaws.com
sim allowed s3:GetObject "arn:aws:s3:::build-artifacts/*"
sim allowed s3:ListBucket "arn:aws:s3:::build-artifacts"
echo; echo "## ci user, things it must NOT be able to do"
sim denied ecr:PutImage "$OTHERREPO"
sim denied ecr:CreateRepository '*'
sim denied ecr:DeleteRepository "$REPO"
sim denied ecr:BatchDeleteImage "$REPO"
sim denied ecs:UpdateService "$OTHERSVC"
sim denied ecs:CreateService '*'
sim denied ecs:DeleteService "$SVC"
sim denied ecs:RunTask '*'
sim denied iam:PassRole "$OTHERROLE" ecs-tasks.amazonaws.com
sim denied iam:PassRole "$ROLE" ec2.amazonaws.com
sim denied s3:PutObject "arn:aws:s3:::build-artifacts/*"
sim denied s3:DeleteObject "arn:aws:s3:::build-artifacts/*"
sim denied s3:GetObject "arn:aws:s3:::some-other-bucket/*"
sim denied iam:CreateUser '*'
sim denied ec2:DescribeInstances '*'
echo; echo "## AWS IAM Access Analyzer validate-policy on the rendered policy"
a accessanalyzer validate-policy --policy-type IDENTITY_POLICY --policy-document "file://$(dirname "$0")/../task4-ci-policy/rendered/ci-policy.json" --query 'findings[].[findingType,issueCode,findingDetails]' --output text 2>&1 | cut -c1-200 | sed 's/^$/(none)/'
[ "$(a accessanalyzer validate-policy --policy-type IDENTITY_POLICY --policy-document "file://$(dirname "$0")/../task4-ci-policy/rendered/ci-policy.json" --query 'length(findings)' --output text 2>&1)" = 0 ] && echo "  no findings"
echo; [ $fail -eq 0 ] && echo "RESULT: all expectations met" || echo "RESULT: MISMATCHES FOUND"
} 2>&1 | sed -E "s/$A_ID/<ACCOUNT-A>/g"
exit $fail
