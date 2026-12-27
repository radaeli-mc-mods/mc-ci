#!/usr/bin/env bash
set -euo pipefail
usage='Usage: create-environment.sh OWNER/REPO REVIEWER_LOGIN curseforge|modrinth [--apply]'
[[ $# -ge 3 && $# -le 4 && ${4:---apply} == --apply ]] || { echo "$usage" >&2; exit 2; }
repo=$1; reviewer=$2; environment=$3
[[ $repo =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && $reviewer =~ ^[A-Za-z0-9-]+$ && $environment =~ ^(curseforge|modrinth)$ ]] || { echo "$usage" >&2; exit 2; }
visibility=$(gh api "repos/$repo" --jq .visibility)
[[ $visibility == public ]] || { echo 'Required reviewers require a public repository on Free.' >&2; exit 1; }
reviewer_id=$(gh api "users/$reviewer" --jq .id)
existing=$(gh api "repos/$repo/environments" --paginate --jq '.environments[].name')
if grep -Fxq "$environment" <<< "$existing"; then
  echo "Environment $environment already exists; inspect and configure it manually." >&2; exit 1
fi
echo "Environment: $environment in $repo; reviewer: $reviewer ($reviewer_id); allowed refs: v* tags"
if [[ ${4:-} != --apply ]]; then echo 'Dry run. Re-run with --apply to create it.'; exit; fi
printf '{"wait_timer":0,"prevent_self_review":false,"reviewers":[{"type":"User","id":%s}],"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}' "$reviewer_id" |
  gh api --method PUT "repos/$repo/environments/$environment" --input - >/dev/null
printf '{"name":"v*","type":"tag"}' | gh api --method POST "repos/$repo/environments/$environment/deployment-branch-policies" --input - >/dev/null
echo "Created environment $environment."
