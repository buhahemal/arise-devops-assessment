#!/usr/bin/env bash
# Shows the Task 5 tests actually catch the bugs: re-introduce both and expect failures.
set -uo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); cp -r task5-bugfix/*.tf task5-bugfix/tests "$T/"
sed -i.bak 's#:role/roleB#:user/roleB#; s#\[local.bucket_arn, "${local.bucket_arn}/\*"\]#"*"#' "$T/fixed.tf"
{ echo "== tests against the BUGGY version (expected: both fail)"
  ( cd "$T" && terraform init -backend=false -input=false >/dev/null 2>&1; terraform test 2>&1 | sed $'s/\x1b\\[[0-9;]*m//g' | grep -E 'run "|Success|Failure' )
  echo; echo "== tests against the FIXED version (expected: both pass)"
  ( cd task5-bugfix && terraform test 2>&1 | sed $'s/\x1b\\[[0-9;]*m//g' | grep -E 'run "|Success|Failure' ); } | tee docs/evidence/layer1/task5-negative-check.txt
rm -rf "$T"
