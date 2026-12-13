#!/usr/bin/env bash
# Layer 1 evidence: terraform plan for every root with dummy credentials and no AWS calls.
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test
OUT=docs/evidence/layer1; mkdir -p "$OUT"
run() { # name dir args...
  local name=$1 dir=$2; shift 2
  ( cd "$dir" && terraform init -backend=false -input=false >/dev/null &&
    terraform plan -input=false -refresh=false "$@" ) 2>&1 | sed $'s/\x1b\\[[0-9;]*m//g' > "$OUT/plan-$name.txt"
  echo "$name: $(grep -E '^Plan:|^Error|Error:' "$OUT/plan-$name.txt" | head -1)"
}
# task1 has a remote backend block; plan a temp copy without it so no backend is needed offline.
T=$(mktemp -d); cp -r task1-ec2/. "$T/"; rm -f "$T/backend.tf" "$T/backend.hcl.example" "$T/backend.floci.hcl.example"
run task1-ec2 "$T" -var offline=true -var ami_id=ami-0123456789abcdef0
rm -rf "$T"
run task2-bootstrap task2-backend/bootstrap -var offline=true -var state_bucket_name=arise-demo-tfstate -var lock_table_name=arise-demo-tflock
run task3-account-a task3-iam/account-a -var offline=true -var account_a_id=000000000000 -var account_b_id=111111111111
run task3-account-b task3-iam/account-b -var offline=true -var account_a_id=000000000000 -var account_b_id=111111111111 -var bucket_name=arise-demo-shared-bucket
run task4-ci-policy task4-ci-policy -var offline=true
run task5-bugfix task5-bugfix -var offline=true -var bucket_name=arise-demo-shared-bucket
