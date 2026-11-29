#!/usr/bin/env bash
# Decides whether a push to the default branch should be released.
#
# Releases when shard.yml changed in this push and its version has no release yet.
# Writes `version` and `release` to $GITHUB_OUTPUT.
#
# Env: GITHUB_OUTPUT, GITHUB_SHA, BEFORE (github.event.before), GH_TOKEN
set -euo pipefail

version=$(sed -n 's/^version:[[:space:]]*//p' shard.yml | tr -d "\"'" | head -n1)
if [ -z "$version" ]; then
  echo "::error::no version found in shard.yml"
  exit 1
fi
echo "version=$version" >> "$GITHUB_OUTPUT"
echo "shard.yml version: $version"

if [ -n "${BEFORE:-}" ] && [ "$BEFORE" != "0000000000000000000000000000000000000000" ] \
  && git cat-file -e "${BEFORE}^{commit}" 2>/dev/null; then
  changed=$(git diff --name-only "$BEFORE" "$GITHUB_SHA")
else
  changed=$(git show --name-only --format= "$GITHUB_SHA")
fi
echo "changed files:"
echo "$changed"

if ! printf '%s\n' "$changed" | grep -qx 'shard.yml'; then
  echo "shard.yml unchanged — skipping release"
  echo "release=false" >> "$GITHUB_OUTPUT"
  exit 0
fi

# A draft counts as not released: it means an earlier run failed to publish, and
# create-release.sh replaces it. Only a published release stops this one.
if [ "$(gh release view "v$version" --json isDraft --jq .isDraft 2>/dev/null || true)" = "false" ]; then
  echo "release v$version already exists — skipping release"
  echo "release=false" >> "$GITHUB_OUTPUT"
  exit 0
fi

echo "release=true" >> "$GITHUB_OUTPUT"
