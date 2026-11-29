#!/usr/bin/env bash
# Checksums the downloaded binaries and creates the GitHub release for v<version>.
#
# Env: VERSION, GITHUB_SHA, GH_TOKEN
set -euo pipefail

(cd dist && sha256sum -- *.tar.gz | tee SHA256SUMS.txt)

gh release create "v${VERSION:?}" \
  --target "$GITHUB_SHA" \
  --title "v$VERSION" \
  --generate-notes \
  dist/*.tar.gz dist/SHA256SUMS.txt
