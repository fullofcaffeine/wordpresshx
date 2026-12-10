#!/usr/bin/env bash
set -euo pipefail

# Make this checkout the browser SDK of compiled wphx runtimes. `wphx build`
# compiles a plugin's editor entry with the Genes profile, Haxe libraries, and
# @wordpress/scripts build tooling under <runtime>/browser-sdk.
#
# The link points at the whole checkout, including .git and node_modules. Use
# it only on a runtime that runs from this checkout: packages/cli/build, which
# packages/cli/scripts/build.sh links (the CLI's .npmignore excludes
# build/browser-sdk), or a private runtime copy. Never use it on a runtime
# that is packed as the CLI package.

if (( $# == 0 )); then
  echo "usage: expose-browser-sdk.sh <compiled-wphx-directory> [...]" >&2
  exit 2
fi

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
if [[ ! -f "${repository_root}/packages/gutenberg/build-tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js" ]]; then
  echo "install the Gutenberg build tooling first: npm --prefix packages/gutenberg/build-tooling ci --omit=dev --ignore-scripts" >&2
  exit 1
fi

for runtime_root in "$@"; do
  if [[ ! -d "${runtime_root}" ]] || [[ -L "${runtime_root}" ]]; then
    echo "compiled wphx runtime must be a real directory: ${runtime_root}" >&2
    exit 1
  fi
  target="${runtime_root}/browser-sdk"
  if [[ -e "${target}" ]] || [[ -L "${target}" ]]; then
    echo "refusing to replace an existing runtime browser SDK: ${target}" >&2
    exit 1
  fi
  ln -s "${repository_root}" "${target}"
done
