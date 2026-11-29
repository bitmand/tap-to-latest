#!/usr/bin/env bash
# Packages bin/tap-to-latest as dist/tap-to-latest-v<version>-<target>.tar.gz
# and smoke-tests the binary.
#
# Env: VERSION, TARGET
set -euo pipefail

name="tap-to-latest-v${VERSION:?}-${TARGET:?}"

mkdir -p "dist/$name"
cp bin/tap-to-latest LICENSE README.md "dist/$name/"
tar -czf "dist/${name}.tar.gz" -C dist "$name"
rm -rf "dist/$name"

./bin/tap-to-latest --version
