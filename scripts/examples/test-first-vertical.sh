#!/usr/bin/env bash
set -euo pipefail

# Build examples/first-vertical (Recipe Cards) with `wphx build` and check it
# in real WordPress 7.0: install the plugin ZIP through WordPress's upload
# installer, activate it, check its hooks, REST routes and settings page over
# HTTP, insert and edit its block in the editor with Playwright, and remove
# the plugin. The same ZIP is then installed, used over HTTP and removed in
# WordPress 7.0 on PHP 7.4, the lowest PHP its header accepts.
# scripts/examples/test-first-vertical.py lists every check.
#
# With --current-wordpress it runs the same checks in the current WordPress
# release in place of 7.0, without the part on PHP 7.4.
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

# The build installs the Gutenberg build tooling (or finds a completed install
# of its current lock); that tooling's playwright package drives the editor.
npm --prefix "${package_root}" run build

python3 "${repository_root}/scripts/examples/test-first-vertical.py" "$@" "${package_root}/build/wphx.js"
echo "first-vertical WordPress check passed"
