#!/usr/bin/env bash
set -euo pipefail

# Build examples/first-vertical (Recipe Cards) with `wphx build` and check it
# in real WordPress 7.0: install the plugin ZIP through WordPress's upload
# installer, activate it, check its hooks, REST routes and settings page over
# HTTP, insert and edit its block in the editor with Playwright, and remove
# the plugin. scripts/examples/test-first-vertical.py lists every check.
#
# This one command does its own setup: it builds wphx with the README's build
# command, `npm --prefix packages/cli run build` (packages/cli/scripts/build.sh),
# which installs the pinned tools and libraries the build needs and writes
# packages/cli/build/wphx.js. It removes its temporary directories and the
# WordPress containers when it ends; packages/cli/build stays.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
package_root="${repository_root}/packages/cli"

for command_name in docker git npm python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "the first-vertical WordPress check requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null
docker compose version >/dev/null

npm --prefix "${package_root}" run build
# The same build tooling's playwright package drives the editor.
if [[ ! -f "${repository_root}/packages/gutenberg/build-tooling/node_modules/playwright/package.json" ]]; then
  npm --prefix "${repository_root}/packages/gutenberg/build-tooling" ci --ignore-scripts --no-audit --no-fund
fi

python3 "${repository_root}/scripts/examples/test-first-vertical.py" "${package_root}/build/wphx.js"
echo "first-vertical WordPress check passed"

# The generated WordPress 7.0 core hook contracts: generator rules, the
# committed CoreHooks.hx against the pinned image, and a plugin on generated
# contracts in WordPress 7.0. They run here, where wphx is built and the
# WordPress image is pulled.
bash "${repository_root}/scripts/wordpress-hooks/test.sh" "${package_root}/build/wphx.js"
