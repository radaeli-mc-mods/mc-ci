#!/usr/bin/env bash
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf 'mod_version=1.2.3-beta.1\n' > "$tmp/gradle.properties"
[[ $(bash "$root/scripts/read-version.sh" "$tmp/gradle.properties") == 1.2.3-beta.1 ]]
printf 'mod_version=1.2.3-01\n' > "$tmp/gradle.properties"
if bash "$root/scripts/read-version.sh" "$tmp/gradle.properties"; then exit 1; fi
printf 'mod_version=1.2.3\nmod_version=2.0.0\n' > "$tmp/gradle.properties"
if bash "$root/scripts/read-version.sh" "$tmp/gradle.properties"; then exit 1; fi
cat > "$tmp/CHANGELOG.md" <<'EOF'
# Changelog
## [1.2.3] - 2026-11-02

First release.
## 1.2.2

Earlier release.
EOF
[[ $(bash "$root/scripts/changelog-section.sh" 1.2.3 "$tmp/CHANGELOG.md") == $'## [1.2.3] - 2026-11-02\n\nFirst release.' ]]
[[ $(bash "$root/scripts/changelog-section.sh" 1.2.2 "$tmp/CHANGELOG.md") == *'Earlier release.'* ]]
if bash "$root/scripts/changelog-section.sh" 9.9.9 "$tmp/CHANGELOG.md"; then exit 1; fi

mkdir "$tmp/release"
cd "$tmp/release"
git init -q -b main
git config user.name 'Test'
git config user.email 'test@example.com'
git config commit.gpgsign false
printf 'mod_version=0.1.0\n' > gradle.properties
git add gradle.properties
git commit -qm 'Release 0.1.0'
git -c tag.gpgsign=false tag -am 'Release 0.1.0' v0.1.0
git commit -qm 'Add Fabric support' --allow-empty
export RUNNER_TEMP="$tmp" GITHUB_OUTPUT="$tmp/release-output" GITHUB_REPOSITORY='example/mod'
export MATRIX='{"include":[{"id":"forge-1.20.1","task":":forge:build"},{"id":"neoforge-1.21.1","task":":neoforge:build"},{"id":"neoforge-26.1.2","task":":neoforge26:build"},{"id":"fabric-1.21.1","task":":fabric:build"}]}'
export DEFAULT_BRANCH=main GITHUB_REF=refs/heads/main GITHUB_EVENT_NAME=workflow_dispatch
export TARGET=fabric-1.21.1 RELEASE_VERSION=0.1.0

prepare_release() {
  : > "$GITHUB_OUTPUT"
  bash "$root/scripts/prepare-release.sh"
}

prepare_release
grep -Fx 'version=0.1.0' "$GITHUB_OUTPUT"
grep -Fx 'matrix={"include":[{"id":"fabric-1.21.1","task":":fabric:build"}]}' "$GITHUB_OUTPUT"

if TARGET=unknown prepare_release; then exit 1; fi
if TARGET='' prepare_release; then exit 1; fi
if RELEASE_VERSION='' prepare_release; then exit 1; fi
if RELEASE_VERSION=0.1.1 prepare_release; then exit 1; fi
if GITHUB_REF=refs/heads/feature prepare_release; then exit 1; fi
if GITHUB_EVENT_NAME=push prepare_release; then exit 1; fi

GITHUB_EVENT_NAME=push GITHUB_REF=refs/tags/v0.1.0 TARGET='' RELEASE_VERSION='' prepare_release
grep -Fx "matrix=$MATRIX" "$GITHUB_OUTPUT"
if GITHUB_REF=refs/tags/v0.1.1 TARGET='' RELEASE_VERSION='' prepare_release; then exit 1; fi

git checkout --orphan unrelated -q
git commit -qm 'Unrelated history'
if prepare_release; then exit 1; fi
git tag -d v0.1.0 >/dev/null
if prepare_release; then exit 1; fi

mkdir "$tmp/bin"
cat > "$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
[[ $2 == repos/example/mod/environments/modrinth ]] || exit 9
[[ $FAKE_ENVIRONMENT != missing ]] || { echo '{"message":"Not Found"}'; exit 1; }
jq -r "$4" <<< "$FAKE_ENVIRONMENT"
EOF
chmod +x "$tmp/bin/gh"
require_reviewers() { PATH="$tmp/bin:$PATH" FAKE_ENVIRONMENT=$1 bash "$root/scripts/require-reviewers.sh" modrinth; }
require_reviewers '{"protection_rules":[{"type":"branch_policy"},{"type":"required_reviewers"}]}'
if require_reviewers '{"protection_rules":[]}'; then exit 1; fi
if require_reviewers '{"protection_rules":[{"type":"branch_policy"}]}'; then exit 1; fi
if require_reviewers missing; then exit 1; fi

printf 'Script tests passed\n'
