# NOTES

<!-- DRAFT for Hemal to edit in his own voice before submission. Lines marked HEMAL: are places only you can fill in. -->

Status key used below: **offline** = `terraform test` with mocked AWS plus `validate`/`plan`/`checkov` (no AWS account). **floci** = applied to the Floci emulator. **aws** = run on real AWS accounts. Each section says which of these it has been through. Right now: offline for everything, floci for Task 2 only, aws for all five tasks (two real accounts, everything applied, tested and then destroyed; see `docs/evidence/layer3/`).

## Task 1: multi-instance EC2

One variable, `instances`, a map of name to settings (type, root volume type and size, public key, optional `iops`, optional `protected`). Instances, key pairs and tags all come from that one map with `for_each`; there are no per-instance resource blocks. The five I used, each with a different instance type, root volume type, root volume size and key pair: `web-01` t3.micro/gp3/20 GB, `app-01` t3.small/gp2/30 GB, `cache-01` r5.large/io1/50 GB (2000 iops), `worker-01` c5.large/standard/40 GB, `db-01` m5.large/**io2**/100 GB (3000 iops). The assignment says each instance differs, so the module enforces it: validation rejects duplicate instance types, volume types, sizes or public keys. Every instance gets `Name`, `Environment` and `Owner` tags and its own key pair, created from a public key, so no private key ever lands in state.

**Which instance is protected, and why: `db-01`.** It is the stateful one (database host on provisioned-IOPS storage). Losing or replacing it costs data and a long rebuild, while the other four are stateless and can be recreated from the same code. So `db-01` has `lifecycle { prevent_destroy = true }`.

**Why there are two `aws_instance` blocks.** `prevent_destroy` has to be a literal, it can't depend on `each.value`. To keep it on one instance only, the module splits the single map into `protected = true` entries (one resource block with `prevent_destroy`) and the rest (a second block without it). Both are still driven by the same variable. I also set `disable_api_termination = true` on the protected instance, because `prevent_destroy` only stops Terraform; it does nothing against someone terminating the instance in the console or CLI.

**Caveat I want to be upfront about.** Flipping `protected` on an existing instance moves it between the two resource blocks, which Terraform plans as destroy plus create, and `prevent_destroy` will (correctly) refuse it. The fix is a `moved` block or `terraform state mv`. I checked it on real AWS: when I moved the `protected` flag from `db-01` to `web-01`, the plan wanted to destroy `db-01` and failed with `Instance cannot be destroyed`; setting `db-01` alone to unprotected is rejected earlier by the module's own validation (at least one instance must stay protected).

Other choices: IMDSv2 required, encrypted root volumes, detailed monitoring and EBS-optimized on (these came from checkov). The variable has validation blocks: exactly 5 instances, all four attributes distinct, at least one io1/io2 volume (implied by five distinct root types, since only gp2, gp3, io1, io2 and standard can be root volumes), `iops` required for io1/io2, at least one protected instance. The magnetic `standard` type is the least common choice; it did launch on the c5.large on real AWS.
Outputs: `instance_ids` (name to ID) and `private_ips` (name to private IP).
Proof: offline (14 module tests, `make guards` for the lifecycle settings that `terraform test` cannot see, plan shows 10 resources). Not applied on floci: my first attempt failed with `collecting instance settings: empty result` because Floci runs EC2 as real Docker containers and needs the Docker socket mounted into it, which I chose not to grant. I deleted that failed run's output rather than leave it as evidence of anything. aws (Account A, `ap-south-1`): all five instances launched from the S3 backend. I checked what AWS built: five different instance types, five different volume types (gp3, gp2, io1, standard, io2), five different sizes, five different key pairs, all encrypted, tags correct. `terraform destroy` was refused for `db-01`, a direct `aws ec2 terminate-instances` on `db-01` was refused (`OperationNotPermitted`, from `disable_api_termination`), and all five instances stayed up. I then switched the protection off on purpose in a temporary edit (reverted afterwards), destroyed everything, and confirmed nothing was left. Evidence: `docs/evidence/layer3/` (account ID replaced with `<ACCOUNT-A>`).

## Task 2: remote state and locking

`task2-backend/bootstrap` creates a versioned, encrypted, private S3 bucket (TLS-only policy) and a DynamoDB table with hash key `LockID`. It keeps *local* state on purpose: the backend can't store its own state before it exists. The Task 1 root then has `backend "s3" {}` and gets its values through `-backend-config`, so the same code works on AWS and on an emulator.

**Today, with local state, if two people run `apply` at once.** State is a file, `terraform.tfstate`, in whoever's working directory runs it. Terraform's lock on it is just a local file lock, which only protects two runs on the *same* machine and directory. Two people have two copies of the file. Both plan against their own copy, both create things, and the copies diverge: the one who finishes last (or whose file gets shared or committed last) overwrites the other's record, so Terraform "forgets" resources that exist, duplicates others, or later tries to destroy something it no longer tracks.

**With the backend.** There is one shared state object in S3. Before any operation that writes state, Terraform does a conditional `PutItem` of a lock record into DynamoDB. If someone already holds it, the write fails and the second person gets `Error acquiring the state lock`, with who holds it, since when, and which operation. They wait or retry; nobody writes state concurrently. After a crash, `terraform force-unlock <ID>` clears a stuck lock.

Proof (floci): `docs/evidence/layer2/lock-contention.txt` shows the lock item in DynamoDB while a first apply waits at its prompt, the second apply failing with `ConditionalCheckFailedException` and the lock details, and the lock gone afterward. I used a tiny `task2-backend/lock-demo` root for this because Task 1's EC2 part can't run on the emulator. The leftover `...-md5` item is the state checksum, not a lock.

The same lock test then ran on real AWS (S3 + DynamoDB in `ap-south-1`) with the same result: `docs/evidence/layer3/task2-lock-contention.txt`. I emptied the versioned bucket and destroyed the backend afterwards.

Note: Terraform now deprecates `dynamodb_table` in favor of S3-native locking (`use_lockfile`). The assignment asks for DynamoDB, so I used it; in a new setup I'd use `use_lockfile`.

## Task 3: multi-account IAM and cross-account access

Layout: `task3-iam/account-a` and `task3-iam/account-b`, each its own root with its own provider (`profile` + `allowed_account_ids`, so it refuses to run in the wrong account). Apply **A first**: IAM rejects a trust policy naming a principal that doesn't exist yet.

- `group1` (CLI only): `engine`, `ci`. They have no console login profile, so they cannot sign in to the console. Their only group permission is to assume `roleB`. I did not create access keys for them in Terraform (a key would sit in state); they are issued out-of-band.
- `group2` (console + CLI, full access): `alice`, `bob`. They have console passwords (reset required at first sign-in) and the AWS-managed `AdministratorAccess` policy. I added one guard: an explicit `Deny` on everything except MFA setup and password change unless the session used MFA. An explicit deny beats an allow, so the admin power only works in an MFA session, and they can still enrol an MFA device before they have one.
- `roleA`: `Allow` + `NotAction ["iam:*"]` on `*`, i.e. everything except IAM. Only MFA-authenticated `alice` and `bob` can assume it (trust policy with `aws:MultiFactorAuthPresent = true`).
- `roleB`: assumable only by `engine` and `ci`; its only permission is `sts:AssumeRole` on `roleC` in Account B.
- `roleC` (Account B): trust is exactly `arn:aws:iam::<A>:role/roleB`; permissions are `s3:*` on one named bucket and its objects only.

**Why `group2` gets `AdministratorAccess` directly.** The assignment says full console and CLI access, so I attached the AWS-managed `AdministratorAccess` policy instead of making them step into a role. The MFA deny is my addition; without it, a leaked console password would be full admin. `roleA` (everything except IAM) is a separate role, as specified; `alice` and `bob` can assume it too, but they already hold broader rights, so in a real design I'd drop one of the two.

**Would I give `engine` and `ci` IAM users with access keys in production? No.** Long-lived keys leak (laptops, logs, repos), they don't expire on their own, and they're hard to attribute and rotate. What I'd do instead: CI gets short-lived credentials through OIDC federation (the pipeline's identity token is exchanged for a role session, restricted to the specific repo and branch in the trust policy); anything running on AWS uses an instance, task or Lambda role; humans sign in through IAM Identity Center with short sessions and MFA. If a key is truly unavoidable: one narrowly-scoped key, rotated, alarmed on use, never given console access. Here the users exist only because the assignment asks for them. HEMAL: add one line from your Edmingle experience if you have a real example.

**Why trust roleB's ARN and not the whole Account A root.** Trusting `arn:aws:iam::<A>:root` means "any principal in Account A that Account A's own IAM allows to call `sts:AssumeRole` on roleC". Account B then depends on how well Account A is administered: any A admin could grant any user or role access to B's bucket and B would never see it. Trusting `role/roleB` names one role, so the set of identities that can ever reach roleC is fixed in B's own policy. (Cross-account needs both sides anyway: B's trust policy *and* an `sts:AssumeRole` permission on A's side, which is why roleB has that one permission.) I checked this on real AWS: an Account A administrator that is not `roleB` was denied on `roleC`, but could assume a temporary demo role in Account B that trusted Account A's root (section 6 of `docs/evidence/layer3/task3-cross-account.txt`). One more detail: IAM stores the principal's unique ID behind the ARN. If roleB is deleted and recreated with the same name, the trust policy no longer matches until it is re-applied.

Things I'd flag in review: the console users' generated initial passwords sit (sensitive, never output) in Terraform state, so state must be protected like a secret. `Allow NotAction iam:*` is the correct way to say "everything but IAM", but it also covers services like Organizations, so a real roleA would be narrower. Excluding `iam:*` also removes `iam:PassRole` and `iam:CreateServiceLinkedRole`. That blocks the most common privilege-escalation path, but it is also a real cost: roleA cannot launch EC2 with an instance profile or deploy ECS/Lambda with a role, and the first use of some services (load balancers, RDS) needs their service-linked role created. I kept the literal "everything except IAM" from the assignment; a production roleA would allow `iam:PassRole` for named roles and `iam:CreateServiceLinkedRole` with conditions.

Proof: offline (14 tests across both roots). floci: not run (Floci's IAM/STS coverage is partial, so it wouldn't prove anything). aws (two accounts): applied A then B and ran `scripts/layer3-iam.sh` with temporary keys for `engine` and `ci` (Terraform makes none; the script creates them in memory and deletes them on exit). Results in `docs/evidence/layer3/task3-cross-account.txt`: `engine` could assume `roleB` and `roleB` could assume `roleC` in Account B; `roleC` could read and write the named bucket but was denied on another bucket in the same account and on listing buckets; `roleB` itself could do nothing else (S3 and EC2 denied); `engine` and `ci` assuming `roleC` directly were denied; an Account A administrator that is not `roleB` was denied on `roleC`, `roleB` and `roleA`; `engine` and `ci` have no console login, `alice` and `bob` do. A separate simulation (`docs/evidence/layer3/task3-group2-admin.txt`) shows `alice` is allowed everything in an MFA session, is explicitly denied without MFA (except MFA setup and password change), and `engine` has no admin power. Then everything was destroyed and checked.

## Task 4: least-privilege policy for `ci`

Policy: `task4-ci-policy/ci-policy.json.tftpl` (rendered example in `rendered/ci-policy.json`), attached to user `ci`. It allows only:

| Need | Allowed |
|---|---|
| Push a Docker image | `ecr:GetAuthorizationToken` on `*` (it can't be scoped); `BatchCheckLayerAvailability`, `InitiateLayerUpload`, `UploadLayerPart`, `CompleteLayerUpload`, `PutImage` on the one repository ARN |
| Deploy a task definition to one service | `ecs:RegisterTaskDefinition`, `ecs:DescribeTaskDefinition` on `*` (no resource-level support); `ecs:UpdateService`, `ecs:DescribeServices` on the one service ARN; `iam:PassRole` for the task and execution roles only, and only to `ecs-tasks.amazonaws.com` |
| Read build artifacts | `s3:GetObject` on `bucket/*`; `s3:ListBucket`, `s3:GetBucketLocation` on the bucket |

**Deliberately left out, and why:**
- ECR pull actions (`BatchGetImage`, `GetDownloadUrlForLayer`): the push sequence doesn't need them as far as I know. Some Docker/buildx push paths also call `BatchGetImage` to check for an existing manifest, so I'll confirm on real AWS and add it if the push fails.
- ECR repository management (create, delete, lifecycle and repository policies, deleting images): that's infrastructure, not deployment.
- `ecs:CreateService`, `DeleteService`, `RunTask`, `StopTask`, cluster changes: CI updates an existing service; it doesn't create or remove infrastructure.
- Any S3 write, delete, ACL or bucket-policy action, and any other bucket: the requirement is read-only on one bucket. `s3:ListAllMyBuckets` also stays out.
- `s3:GetObjectVersion` and `kms:Decrypt`: needed only if the bucket is versioned and read by version, or encrypted with a customer KMS key. Not stated, so not granted.
- Every other `iam:*` action and any unrestricted `iam:PassRole`: PassRole is the classic escalation path, so it is limited to named roles plus a service condition.
- CloudWatch Logs, Secrets Manager, SSM: not part of the three jobs.

Proof: offline (7 tests: no wildcard of any kind in actions, `Resource: *` only for the three unscopable actions, S3 limited to an allow-list of three read actions, PassRole conditioned, ARNs scoped; checkov). aws: attached to the real `ci` user and simulated with `iam simulate-principal-policy` (`scripts/layer3-ci-policy.sh`): the 12 needed actions are allowed and 15 forbidden ones are denied (other repo, other service, other bucket, any S3 write, repo creation or deletion, `RunTask`, PassRole to another role or to a service other than ECS tasks, IAM and EC2 calls). AWS IAM Access Analyzer `validate-policy` reported no findings. Not tested: a real `docker push` to a real ECR repository, so the `BatchGetImage` question above is still open.

## Task 5: find and fix the bug

Files: `task5-bugfix/broken.tf.txt` (the original) and `fixed.tf`.

**Bug 1, the trust policy.** The principal is `arn:aws:iam::000000000000:user/roleB`. `roleB` is a *role*, not a user. When roleB calls `sts:AssumeRole`, AWS sees an assumed-role session of `role/roleB`, which can never match an ARN of type `user/`. Worse, IAM checks that principals named in a trust policy exist when the policy is saved, and there is no user called `roleB`, so creating `roleC` fails with `MalformedPolicyDocument: Invalid principal in policy`. (If a user with that name did exist, then that user, not the role, would be the one allowed in, which is a different and worse bug.) Fix: `arn:aws:iam::000000000000:role/roleB`. I confirmed the failure on real IAM: creating the role with the original principal returns `MalformedPolicyDocument: Invalid principal in policy: "AWS":"arn:aws:iam::<account>:user/roleB"` and creates nothing (`docs/evidence/layer3/task5-bug1-real.txt`).

**Bug 2, the permissions policy.** `Action = "s3:*"` with `Resource = "*"` gives roleC full access to every bucket and object in Account B, not the single named bucket the task asks for. Fix: `Resource` is the bucket ARN (bucket-level actions) plus `bucket-arn/*` (object-level actions), and nothing else.

Even with both fixed it only works if roleB's own identity policy allows `sts:AssumeRole` on roleC (Task 3 does that) and roleB exists in Account A before roleC is applied.

Proof: offline: two tests that pass on `fixed.tf` and fail when both bugs are put back (`scripts/task5-negative-check.sh`, output in `docs/evidence/layer1/task5-negative-check.txt`). The tests inspect the configured policy arguments, not the rendered JSON document, because the mocked provider can't render it; the real rendered document is only checked on real AWS.
