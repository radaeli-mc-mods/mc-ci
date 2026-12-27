#!/usr/bin/env bash
set -euo pipefail
scripts=$(dirname "$0")

fail() {
  echo "::error::$1" >&2
  exit 1
}

version=$(bash "$scripts/read-version.sh")
tag="refs/tags/v$version"
matrix=$MATRIX
if [[ -n $TARGET || -n $RELEASE_VERSION ]]; then
  [[ -n $TARGET && -n $RELEASE_VERSION ]] || fail 'Manual releases require both target and release-version'
  [[ $GITHUB_EVENT_NAME == workflow_dispatch && $GITHUB_REF == "refs/heads/$DEFAULT_BRANCH" ]] ||
    fail 'Run a manual target release from the default branch'
  [[ $RELEASE_VERSION == "$version" ]] || fail 'release-version does not match mod_version'
  git show-ref --verify --quiet "$tag" || fail 'The release tag does not exist'
  git merge-base --is-ancestor "$tag" HEAD || fail 'The release tag must be in the history of this branch'
  if ! matrix=$(jq -ce --arg target "$TARGET" '{include: [.include[] | select(.id == $target)]} | select(.include | length == 1)' <<< "$MATRIX"); then
    fail 'target must match one ID in .github/mod-pipeline.json'
  fi
else
  [[ $GITHUB_REF == "$tag" ]] || fail 'Tag does not match mod_version'
fi

if ! bash "$scripts/changelog-section.sh" "$version" > "$RUNNER_TEMP/changelog"; then
  previous=$(git describe --tags --abbrev=0 "$tag^" 2>/dev/null || true)
  if [[ -n $previous ]]; then
    printf 'Changes: https://github.com/%s/compare/%s...v%s\n' "$GITHUB_REPOSITORY" "$previous" "$version" > "$RUNNER_TEMP/changelog"
  else
    printf 'Changes: https://github.com/%s/tree/v%s\n' "$GITHUB_REPOSITORY" "$version" > "$RUNNER_TEMP/changelog"
  fi
fi

delimiter=$(openssl rand -hex 16)
{
  echo "version=$version"
  echo "matrix=$matrix"
  echo "changelog<<$delimiter"
  cat "$RUNNER_TEMP/changelog"
  printf '\nThis release was published from a Github Action\n'
  echo "$delimiter"
} >> "$GITHUB_OUTPUT"
