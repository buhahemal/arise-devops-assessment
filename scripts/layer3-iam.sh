#!/usr/bin/env bash
# Layer 3 evidence for Task 3 (needs Account A and Account B applied).
# Uses TEMPORARY access keys for engine and ci (Terraform deliberately creates none), held only in
# memory and deleted on exit. No secret is ever printed. Output is sanitized of account IDs.
# env: A_PROFILE B_PROFILE A_ID B_ID BUCKET
set -uo pipefail
: "${A_PROFILE:?}" "${B_PROFILE:?}" "${A_ID:?}" "${B_ID:?}" "${BUCKET:?}"
R=ap-south-1
a() { aws --profile "$A_PROFILE" --region $R "$@"; }
b() { aws --profile "$B_PROFILE" --region $R "$@"; }
san() { sed -E "s/$A_ID/<ACCOUNT-A>/g; s/$B_ID/<ACCOUNT-B>/g"; }
EK=""; ES=""; CK=""; CS=""
cleanup() {
  for u in engine ci; do for k in $(a iam list-access-keys --user-name $u --query 'AccessKeyMetadata[].AccessKeyId' --output text 2>/dev/null); do a iam delete-access-key --user-name $u --access-key-id "$k" >/dev/null 2>&1; done; done
  b iam delete-role-policy --role-name roleC-root-trust-demo --policy-name x >/dev/null 2>&1
  b iam delete-role --role-name roleC-root-trust-demo >/dev/null 2>&1
  b s3 rm "s3://$BUCKET/layer3-test.txt" >/dev/null 2>&1
}
trap cleanup EXIT
# run a command; print ALLOWED or DENIED with only the AWS error code. $1 = label; env prefix via CRED_ENV.
res() { local label=$1; shift; local out; out=$("$@" 2>&1); local rc=$?
  if [ $rc -eq 0 ]; then echo "  [ALLOWED] $label"; else code=$(echo "$out" | grep -oE 'AccessDenied[A-Za-z]*|UnauthorizedOperation|NoSuchEntity|OperationNotPermitted' | head -1); echo "  [DENIED ] $label  (${code:-UNEXPECTED ERROR: $(echo "$out" | head -1 | cut -c1-90)})"; fi; return $rc; }
withkey() { local id=$1 sec=$2 tok=${3:-}; shift 3; env AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_ACCESS_KEY_ID="$id" AWS_SECRET_ACCESS_KEY="$sec" ${tok:+AWS_SESSION_TOKEN="$tok"} AWS_DEFAULT_REGION=$R "$@"; }
json() { python3 -c "import sys,json;d=json.load(sys.stdin);print(eval(sys.argv[1]))" "$1"; }

{
echo "## 0. Account A structure (created by Terraform)"
for g in group1 group2; do echo "  $g members: $(a iam get-group --group-name $g --query 'Users[].UserName' --output text | tr '\t' ' ')"; done
for u in engine ci alice bob; do
  if a iam get-login-profile --user-name $u >/dev/null 2>&1; then echo "  $u: console login = yes"; else echo "  $u: console login = no"; fi
done
echo "  roleA policy (Effect, NotAction, Resource): $(a iam get-role-policy --role-name roleA --policy-name admin-except-iam --query 'PolicyDocument.Statement[0].[Effect,NotAction[0],Resource]' --output text | tr '\t' ' ')"
echo "  roleB policy:  $(a iam get-role-policy --role-name roleB --policy-name assume-roleC-only --query 'PolicyDocument.Statement[0].[Action,Resource]' --output text | tr '\t' ' ')"
echo "  roleC trust (Account B): $(b iam get-role --role-name roleC --query 'Role.AssumeRolePolicyDocument.Statement[0].Principal.AWS' --output text)"
echo "  roleC policy (Account B): $(b iam get-role-policy --role-name roleC --policy-name roleC-s3-one-bucket --query 'PolicyDocument.Statement[0].[Action,Resource]' --output text | tr '\t' ' ')"

echo; echo "## 1. temporary keys for engine and ci (deleted on exit)"
K=$(a iam create-access-key --user-name engine --output json); EK=$(echo "$K" | json 'd["AccessKey"]["AccessKeyId"]'); ES=$(echo "$K" | json 'd["AccessKey"]["SecretAccessKey"]')
K=$(a iam create-access-key --user-name ci --output json);     CK=$(echo "$K" | json 'd["AccessKey"]["AccessKeyId"]'); CS=$(echo "$K" | json 'd["AccessKey"]["SecretAccessKey"]')
echo "  created (not shown); waiting for IAM propagation"; sleep 15
echo "  engine is: $(withkey $EK $ES "" aws sts get-caller-identity --query Arn --output text)"

echo; echo "## 2. engine: only the roleB route should work"
res "engine -> s3 ls (no permissions of its own)" withkey $EK $ES "" aws s3 ls
res "engine -> assume roleC directly (must be denied: only roleB may)" withkey $EK $ES "" aws sts assume-role --role-arn arn:aws:iam::$B_ID:role/roleC --role-session-name l3test
RB=$(withkey $EK $ES "" aws sts assume-role --role-arn arn:aws:iam::$A_ID:role/roleB --role-session-name l3 --output json 2>&1) && echo "  [ALLOWED] engine -> assume roleB" || echo "  [DENIED ] engine -> assume roleB"
BI=$(echo "$RB" | json 'd["Credentials"]["AccessKeyId"]'); BS=$(echo "$RB" | json 'd["Credentials"]["SecretAccessKey"]'); BT=$(echo "$RB" | json 'd["Credentials"]["SessionToken"]')
echo "  now acting as: $(withkey $BI $BS $BT aws sts get-caller-identity --query Arn --output text | sed -E 's#/[^/]+$#/<session>#')"
res "roleB -> s3 ls (roleB's only permission is sts:AssumeRole)" withkey $BI $BS $BT aws s3 ls
res "roleB -> ec2 describe-instances" withkey $BI $BS $BT aws ec2 describe-instances --region $R
RC=$(withkey $BI $BS $BT aws sts assume-role --role-arn arn:aws:iam::$B_ID:role/roleC --role-session-name l3 --output json 2>&1) && echo "  [ALLOWED] roleB -> assume roleC (cross-account)" || echo "  [DENIED ] roleB -> assume roleC (cross-account)"
CI_=$(echo "$RC" | json 'd["Credentials"]["AccessKeyId"]'); CSS=$(echo "$RC" | json 'd["Credentials"]["SecretAccessKey"]'); CT=$(echo "$RC" | json 'd["Credentials"]["SessionToken"]')
echo "  now acting as: $(withkey $CI_ $CSS $CT aws sts get-caller-identity --query Arn --output text | sed -E 's#/[^/]+$#/<session>#')"

echo; echo "## 3. roleC: full access to the one bucket, nothing else"
echo hello > /tmp/layer3-test.txt
res "roleC -> s3 cp object into the named bucket" withkey $CI_ $CSS $CT aws s3 cp /tmp/layer3-test.txt s3://$BUCKET/layer3-test.txt
res "roleC -> s3 ls the named bucket" withkey $CI_ $CSS $CT aws s3 ls s3://$BUCKET/
res "roleC -> s3 cp the object back" withkey $CI_ $CSS $CT aws s3 cp s3://$BUCKET/layer3-test.txt -
OTHER=$(b s3api list-buckets --query "Buckets[?Name!='$BUCKET'].Name | [0]" --output text)
res "roleC -> s3 ls ANOTHER bucket in Account B (must be denied)" withkey $CI_ $CSS $CT aws s3 ls s3://$OTHER/
res "roleC -> s3 ls (list all buckets, must be denied)" withkey $CI_ $CSS $CT aws s3 ls
rm -f /tmp/layer3-test.txt

echo; echo "## 4. ci also reaches roleC only through roleB"
res "ci -> assume roleB" withkey $CK $CS "" aws sts assume-role --role-arn arn:aws:iam::$A_ID:role/roleB --role-session-name l3
res "ci -> assume roleC directly (must be denied)" withkey $CK $CS "" aws sts assume-role --role-arn arn:aws:iam::$B_ID:role/roleC --role-session-name l3test

echo; echo "## 5. an Account A admin that is NOT roleB (the profile user, with AdministratorAccess)"
res "A-admin -> assume roleC (must be denied: trust names roleB only)" a sts assume-role --role-arn arn:aws:iam::$B_ID:role/roleC --role-session-name l3test
res "A-admin -> assume roleB (must be denied: trust names engine and ci only)" a sts assume-role --role-arn arn:aws:iam::$A_ID:role/roleB --role-session-name l3test
res "A-admin -> assume roleA (must be denied: alice/bob with MFA only)" a sts assume-role --role-arn arn:aws:iam::$A_ID:role/roleA --role-session-name l3test

echo; echo "## 6. contrast: what trusting the Account A ROOT would have allowed (temporary demo role, deleted on exit)"
b iam create-role --role-name roleC-root-trust-demo --assume-role-policy-document "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":\"sts:AssumeRole\",\"Principal\":{\"AWS\":\"arn:aws:iam::$A_ID:root\"}}]}" >/dev/null 2>&1
sleep 8
res "A-admin -> assume the root-trusting demo role (ALLOWED: any A principal with permission gets in)" a sts assume-role --role-arn arn:aws:iam::$B_ID:role/roleC-root-trust-demo --role-session-name l3test
} 2>&1 | san
