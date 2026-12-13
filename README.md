# ARRISE DevOps assessment: Terraform, remote state and cross-account IAM

Five tasks in one repo. The written answers (which instance is protected and why, the locking explanation, the IAM questions, what was left out of the CI policy, why the Task 5 snippet failed) are in **[NOTES.md](NOTES.md)**.

| Folder | Task |
|---|---|
| `task1-ec2/` | 5 EC2 instances from one `instances` map (module in `modules/ec2-fleet`) |
| `task2-backend/` | S3 + DynamoDB remote state (`bootstrap/`), the backend wiring in `task1-ec2/backend.tf`, and a `lock-demo/` root |
| `task3-iam/` | `account-a/` (groups, users, roleA, roleB) and `account-b/` (roleC + bucket) |
| `task4-ci-policy/` | least-privilege policy for the `ci` user |
| `task5-bugfix/` | the broken snippet and the fix |

## Run the checks (no AWS account needed)

Requires Terraform >= 1.10 and checkov.

```bash
make check      # fmt, validate, terraform test (mocked AWS), checkov, secret scan
scripts/offline-plan.sh   # terraform plan for every root with dummy credentials
```

## What has been validated, and where

| Layer | What it covers | Result | Evidence |
|---|---|---|---|
| 1. Offline | `fmt`, `validate`, 39 `terraform test` cases with a mocked AWS provider, `plan` for all roots, checkov, secret scan | pass (checkov: 102 passed, 0 failed, 18 skipped with written reasons) | `docs/evidence/layer1/` |
| 2. Floci emulator | Task 2: bootstrap apply, state stored in S3, DynamoDB lock contention (`scripts/layer2-floci.sh`) | pass | `docs/evidence/layer2/` |
| 2. Floci emulator | Task 1 EC2 apply | **not run**: Floci launches EC2 as Docker containers and needs the Docker socket | n/a |
| 3. Real AWS (two accounts) | cross-account chain, denied-access checks, `ci` policy, Task 1 apply and destroy protection | **not run yet** | `docs/evidence/layer3/` (empty) |

Not tested here: tflint (not installable via Homebrew on the machine used; `terraform validate` and checkov cover the gap). Account IDs in the code are the assignment's placeholders (`000000000000`, `111111111111`); real runs pass the real IDs through an uncommitted `terraform.tfvars`, and the Task 3 and Task 4 providers set `allowed_account_ids` so they refuse to run in the wrong account. For Task 1, Task 2 and Task 5 pass `allowed_account_ids` yourself on a real run.

## Running against real AWS later

1. Create profiles for the two accounts, then `terraform.tfvars` with the real account IDs (not committed).
2. `task2-backend/bootstrap` → `terraform init -backend-config=backend.hcl` in `task1-ec2`.
3. Apply `task3-iam/account-a` first, then `account-b`.
