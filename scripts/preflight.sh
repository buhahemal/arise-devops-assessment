#!/usr/bin/env bash
# Preflight: does the AWS profile have every permission Terraform will need for a task?
# usage: scripts/preflight.sh <aws-profile> <task>... [--region R] [--expect-account ID]
#   task: task1 | task2 | task3a | task3b | task4 | all
# The action list is derived from the resource types used in the task's folder (preflight-actions.tsv).
# Uses iam:SimulatePrincipalPolicy: it evaluates identity policies and permissions boundaries,
# but NOT organization SCPs, so a pass here is necessary, not sufficient.
set -uo pipefail
cd "$(dirname "$0")/.."
PROFILE=${1:?usage: preflight.sh <aws-profile> <task>... [--region R] [--expect-account ID]}; shift
REGION=ap-south-1; EXPECT=""; TASKS=()
while [ $# -gt 0 ]; do case $1 in
  --region) REGION=$2; shift 2;; --expect-account) EXPECT=$2; shift 2;; *) TASKS+=("$1"); shift;; esac; done
[ ${#TASKS[@]} -eq 0 ] && TASKS=(all)
[ "${TASKS[0]}" = all ] && TASKS=(task1 task2 task3a task3b task4)
[ "$PROFILE" = default ] && { echo "REFUSING: never use the 'default' profile for this assessment."; exit 2; }
dir_for() { case $1 in task1) echo task1-ec2;; task2) echo task2-backend/bootstrap;; task3a) echo task3-iam/account-a;;
  task3b) echo task3-iam/account-b;; task4) echo task4-ci-policy;; *) echo "unknown task $1" >&2; return 1;; esac; }

ID=$(aws --profile "$PROFILE" --region "$REGION" sts get-caller-identity --output json 2>&1) || { echo "FAIL: profile '$PROFILE' cannot call sts:GetCallerIdentity:"; echo "$ID"; exit 1; }
ACCOUNT=$(echo "$ID" | python3 -c 'import sys,json;print(json.load(sys.stdin)["Account"])')
ARN=$(echo "$ID" | python3 -c 'import sys,json;print(json.load(sys.stdin)["Arn"])')
echo "profile=$PROFILE account=$ACCOUNT region=$REGION"
[ -n "$EXPECT" ] && [ "$EXPECT" != "$ACCOUNT" ] && { echo "FAIL: expected account $EXPECT but the profile is $ACCOUNT"; exit 1; }
# assumed-role session ARN -> role ARN (simulate needs the IAM principal, not the session)
SRC=$(echo "$ARN" | sed -E 's#:sts::([0-9]+):assumed-role/([^/]+)/.*#:iam::\1:role/\2#')
case "$SRC" in *:root) echo "NOTE: root user has all permissions; preflight skipped."; exit 0;; esac

declare -a ALL_MISSING=()
for t in "${TASKS[@]}"; do
  d=$(dir_for "$t") || exit 2
  types=$(grep -rhoE '^(resource|data) +"[a-z0-9_]+"' "$d"/*.tf "$d"/modules/*/*.tf 2>/dev/null | sed -E 's/.*"([a-z0-9_]+)"/\1/' | sort -u)
  grep -qE '^\s*backend +"s3"' "$d"/*.tf 2>/dev/null && types="$types backend_s3"
  actions=$( (echo sts:GetCallerIdentity; for ty in $types; do awk -F'\t' -v t="$ty" '$1==t{print $2}' scripts/preflight-actions.tsv | tr ',' '\n'; done) | sed '/^$/d' | sort -u)
  n=$(echo "$actions" | wc -l | tr -d ' ')
  missing=""
  while IFS= read -r chunk; do
    [ -z "$chunk" ] && continue
    # shellcheck disable=SC2086
    out=$(aws --profile "$PROFILE" --region "$REGION" iam simulate-principal-policy --policy-source-arn "$SRC" --action-names $chunk --output json 2>&1) || {
      echo "[$t] CANNOT VERIFY: $(echo "$out" | head -2)"
      echo "     grant the profile iam:SimulatePrincipalPolicy (or AdministratorAccess) and re-run"; ALL_MISSING+=("$t:unverifiable"); continue 2; }
    missing="$missing $(echo "$out" | python3 -c 'import sys,json;print(" ".join(r["EvalActionName"] for r in json.load(sys.stdin)["EvaluationResults"] if r["EvalDecision"]!="allowed"))')"
  done < <(echo "$actions" | xargs -n 40)
  missing=$(echo $missing)
  if [ -z "$missing" ]; then echo "[$t] OK: $n actions allowed"; else echo "[$t] MISSING ($(echo $missing | wc -w | tr -d ' ') of $n): $missing"; ALL_MISSING+=("$t"); fi
done
[ ${#ALL_MISSING[@]} -eq 0 ] && { echo "preflight passed"; exit 0; }
echo "preflight FAILED for: ${ALL_MISSING[*]}"; exit 1
