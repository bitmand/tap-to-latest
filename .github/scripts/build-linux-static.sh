#!/usr/bin/env bash
# Builds the release binary for the host architecture inside the official Alpine
# Crystal image, statically linked against musl so it runs on any Linux.
#
# Env: CRYSTAL_STATIC_IMAGE
set -euo pipefail

docker run --rm -v "$PWD":/src -w /src "${CRYSTAL_STATIC_IMAGE:?}" \
  sh -euc 'shards install --skip-postinstall --skip-executables && shards build --release --no-debug --static'

# The container writes as root; hand the build output back to the runner user.
sudo chown -R "$(id -u):$(id -g)" bin lib .shards 2>/dev/null || true
