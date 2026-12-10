#!/usr/bin/env bash
set -euo pipefail

# Build examples/editor-sidebar and examples/todo-data-store-lab with
# `wphx build` and check them in real WordPress 7.0: install each plugin ZIP
# through WordPress's upload installer, activate it, check how WordPress
# registers its editor script, and use its sidebar in the block editor with
# Playwright. scripts/examples/test-editor-examples.py lists every check.
#
# This one command does its own setup: it builds wphx with the README's build
# command, `npm --prefix packages/cli run build`, which installs the pinned
# tools and libraries the build needs and writes packages/cli/build/wphx.js.
# It removes its temporary directories and the WordPress containers when it
# ends; packages/cli/build stays.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
package_root="${repository_root}/packages/cli"

for command_name in docker git npm python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "the editor examples' WordPress check requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null
docker compose version >/dev/null

npm --prefix "${package_root}" run build
# The build installs only the build tooling's "dependencies"; a bundled package
# missing from them must fail the editor build with its name and the fix.
bash "${repository_root}/packages/gutenberg/scripts/test-missing-build-package.sh"
# The same build tooling's playwright and axe-core packages drive the editor.
# @wordpress/scripts brings both into its "dependencies" closure, so the
# install of the build above is enough.
if [[ ! -f "${repository_root}/packages/gutenberg/build-tooling/node_modules/playwright/package.json" ]]; then
  npm --prefix "${repository_root}/packages/gutenberg/build-tooling" ci --ignore-scripts --no-audit --no-fund
fi

python3 "${repository_root}/scripts/examples/test-editor-examples.py" "${package_root}/build/wphx.js"
echo "editor examples WordPress check passed"
