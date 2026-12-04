#!/usr/bin/env bash
# Runs a Foundry tool installed by yarn. The command wrappers in the
# @foundry-rs npm packages exit with status 0 even when the tool fails, so
# this runs the platform binary directly.
set -euo pipefail

tool=$1
shift

os=$(uname -s | tr '[:upper:]' '[:lower:]')
case $(uname -m) in
x86_64) arch=amd64 ;;
aarch64 | arm64) arch=arm64 ;;
*) echo "unsupported architecture: $(uname -m)" >&2 && exit 1 ;;
esac

exec "$(dirname "$0")/../node_modules/@foundry-rs/$tool-$os-$arch/bin/$tool" "$@"
