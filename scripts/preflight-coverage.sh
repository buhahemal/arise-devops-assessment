#!/usr/bin/env bash
# Fails if a Terraform resource/data type used in the repo has no entry in preflight-actions.tsv,
# so the preflight can never silently under-check a permission.
set -euo pipefail
cd "$(dirname "$0")/.."
used=$(grep -rhoE --include='*.tf' '^(resource|data) +"[a-z0-9_]+"' task* | sed -E 's/.*"([a-z0-9_]+)"/\1/' | sort -u)
known=$(grep -v '^#' scripts/preflight-actions.tsv | cut -f1 | sort -u)
missing=$(comm -23 <(echo "$used") <(echo "$known"))
[ -z "$missing" ] || { echo "preflight-actions.tsv is missing entries for: $missing"; exit 1; }
echo "preflight coverage: all $(echo "$used" | wc -l | tr -d ' ') resource/data types declared"
