#!/usr/bin/env bash
# Layer 2 evidence on the Floci emulator (Docker, :4566): Task 2 remote state + DynamoDB lock.
# Task 1's EC2 apply is NOT run here: Floci launches EC2 instances as real Docker containers and
# needs the Docker socket mounted, which this script deliberately does not grant.
set -euo pipefail
cd "$(dirname "$0")/.."
export AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null
export AWS_ACCESS_KEY_ID=test AWS_SECRET_ACCESS_KEY=test AWS_DEFAULT_REGION=us-east-1 AWS_DEFAULT_OUTPUT=json
EP=http://localhost:4566; OUT=docs/evidence/layer2; mkdir -p "$OUT"
strip() { sed $'s/\x1b\\[[0-9;]*m//g'; }
awsl() { aws --endpoint-url $EP "$@"; }
FLOCI="-var offline=true -var region=us-east-1 -var aws_endpoint=$EP"

docker rm -f arise-floci >/dev/null 2>&1 || true
docker run -d --name arise-floci -p 4566:4566 floci/floci:latest >/dev/null
for i in $(seq 1 30); do awsl sts get-caller-identity >/dev/null 2>&1 && break; sleep 1; done

echo "## 1. bootstrap: state bucket + lock table (local state)"
( cd task2-backend/bootstrap && rm -rf .terraform terraform.tfstate* &&
  terraform init -input=false >/dev/null &&
  terraform apply -input=false -auto-approve $FLOCI -var state_bucket_name=arise-demo-tfstate -var lock_table_name=arise-demo-tflock ) 2>&1 | strip > "$OUT/bootstrap-apply.txt"
tail -6 "$OUT/bootstrap-apply.txt"

echo "## 2. lock-demo root on the S3 backend"
sed 's#task1/terraform.tfstate#lock-demo/terraform.tfstate#' task1-ec2/backend.floci.hcl.example > task2-backend/lock-demo/backend.floci.hcl
cd task2-backend/lock-demo
rm -rf .terraform
terraform init -input=false -reconfigure -backend-config=backend.floci.hcl 2>&1 | strip > "../../$OUT/lockdemo-init.txt"
terraform apply -input=false -auto-approve -var note=first 2>&1 | strip > "../../$OUT/lockdemo-apply.txt"
tail -4 "../../$OUT/lockdemo-apply.txt"
echo "state object in S3:"; awsl s3 ls s3://arise-demo-tfstate/lock-demo/ | tee "../../$OUT/state-object.txt"

echo "## 3. two applies at once"
{ sleep 30; } | terraform apply -input=false -var note=holder > "../../$OUT/holder-apply.txt" 2>&1 &
HOLDER=$!
sleep 8
echo "--- lock item in DynamoDB while the first apply waits at its prompt:" | tee "../../$OUT/lock-contention.txt"
awsl dynamodb scan --table-name arise-demo-tflock --query 'Items[].LockID.S' | tee -a "../../$OUT/lock-contention.txt"
echo "--- second apply (-lock-timeout=0):" | tee -a "../../$OUT/lock-contention.txt"
set +e
terraform apply -input=false -auto-approve -lock-timeout=0 -var note=second 2>&1 | strip | sed "s/Who: .*/Who:       <redacted user@host>/" | tee -a "../../$OUT/lock-contention.txt" | head -20
set -e
kill $HOLDER 2>/dev/null || true; wait $HOLDER 2>/dev/null || true
echo "--- lock released after the first apply ended (only the state checksum item remains, no lock item):" | tee -a "../../$OUT/lock-contention.txt"
awsl dynamodb scan --table-name arise-demo-tflock --query 'Items[].LockID.S' | tee -a "../../$OUT/lock-contention.txt"
