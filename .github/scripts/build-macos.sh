#!/usr/bin/env bash
# Builds the release binary on macOS, dynamically linked against the system libs.
set -euo pipefail

shards install --skip-postinstall --skip-executables
shards build --release --no-debug
