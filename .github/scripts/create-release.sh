#!/usr/bin/env bash
# Checksums the downloaded binaries and creates the GitHub release for v<version>.
#
# `gh release create` with assets creates a draft, uploads, then publishes — and that
# publish sporadically does not take effect while gh still exits 0 (cli/cli#5024),
# leaving an untagged draft behind a green job. So the publish is asserted, and nudged
# once if it did not stick. Asking by tag only ever returns a published release, which
# makes it a check of both the published state and the tag gh creates when publishing.
#
# Env: VERSION, GITHUB_SHA, GITHUB_REPOSITORY, GH_TOKEN
set -euo pipefail

tag="v${VERSION:?}"

(cd dist && sha256sum -- *.tar.gz | tee SHA256SUMS.txt)

# A draft left by an earlier run holds the tag name, so drop it before creating.
if [ "$(gh release view "$tag" --json isDraft --jq .isDraft 2>/dev/null || true)" = "true" ]; then
  echo "removing draft $tag left behind by an earlier run"
  gh release delete "$tag" --yes
fi

gh release create "$tag" \
  --target "$GITHUB_SHA" \
  --title "$tag" \
  --generate-notes \
  dist/*.tar.gz dist/SHA256SUMS.txt

# Publishing and tagging are not atomic for the API, so give them a moment to settle.
published() {
  sleep 10
  gh api "repos/${GITHUB_REPOSITORY:?}/releases/tags/$tag" --jq .html_url
}

if ! published; then
  echo "::warning::$tag did not publish — publishing it explicitly"
  gh release edit "$tag" --draft=false
  published || {
    echo "::error::$tag is still a draft; publish it with: gh release edit $tag --draft=false"
    exit 1
  }
fi
