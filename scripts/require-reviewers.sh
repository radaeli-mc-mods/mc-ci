#!/usr/bin/env bash
# Fails unless the environment exists and requires a reviewer. GitHub creates a missing
# environment without protection, which would publish without approval.
set -euo pipefail
environment=$1
reviewed=$(gh api "repos/$GITHUB_REPOSITORY/environments/$environment" --jq 'any(.protection_rules[]; .type == "required_reviewers")') || reviewed=unknown
if [[ $reviewed != true ]]; then
  echo "::error::The '$environment' environment must exist and have a required reviewer. Create it with mc-ci/scripts/create-environment.sh." >&2
  exit 1
fi
