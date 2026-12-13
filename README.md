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
| 3. Real AWS (Account A only) | Task 1 apply from the S3 backend (5 instances, verified volumes/tags/keys), `terraform destroy` and CLI terminate both refused on `db-01`, deliberate teardown; Task 2 bootstrap and real DynamoDB lock contention, then teardown | pass | `docs/evidence/layer3/` |
| 3. Real AWS (two accounts) | Task 3 applied to both accounts: engine → roleB → roleC works, roleC limited to one bucket, 8 denial checks, root-trust contrast; Task 4 `ci` policy simulated on the live user (27 checks) plus Access Analyzer; Task 5 bug 1 error confirmed on real IAM; all destroyed afterward | pass | `docs/evidence/layer3/` |

Not tested here: tflint (not installable via Homebrew on the machine used; `terraform validate` and checkov cover the gap). Account IDs in the code are the assignment's placeholders (`000000000000`, `111111111111`); real runs pass the real IDs through an uncommitted `terraform.tfvars`, and the Task 3 and Task 4 providers set `allowed_account_ids` so they refuse to run in the wrong account. For Task 1, Task 2 and Task 5 pass `allowed_account_ids` yourself on a real run.

## Permission preflight (run before any real apply)

```bash
make preflight PROFILE=arise-a TASKS="task1 task2 task3a"     # or TASKS=all
```

`scripts/preflight.sh` works out which IAM actions Terraform needs from the resource types used in each task folder (`scripts/preflight-actions.tsv`), simulates them against the profile's identity with `iam:SimulatePrincipalPolicy`, and lists anything missing. It refuses the `default` profile and can check the expected account with `--expect-account`. `make check` runs `scripts/preflight-coverage.sh`, which fails if a resource type is added without declaring its permissions. Limits: the simulation covers identity policies and permissions boundaries, not organization SCPs, so a pass is necessary but not sufficient; if the profile can't call the simulator it reports "cannot verify" rather than passing.

## Running against real AWS

1. Create profiles for the two accounts, then `terraform.tfvars` with the real account IDs (not committed).
2. `task2-backend/bootstrap` → `terraform init -backend-config=backend.hcl` in `task1-ec2`.
3. Apply `task3-iam/account-a` first, then `account-b`.
