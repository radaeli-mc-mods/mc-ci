#!/usr/bin/env bash
set -euo pipefail

if [[ $RELEASE_TYPE == auto ]]; then
  if [[ $VERSION == *alpha* ]]; then
    type=alpha
  elif [[ $VERSION == *beta* ]]; then
    type=beta
  else
    type=release
  fi
else
  type=$RELEASE_TYPE
fi

echo "type=$type" >> "$GITHUB_OUTPUT"
