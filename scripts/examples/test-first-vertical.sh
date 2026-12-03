#!/usr/bin/env bash
set -euo pipefail

# Build examples/first-vertical (Recipe Cards) with `wphx build` and check it
# in real WordPress 7.0: install the plugin ZIP through WordPress's upload
# installer, activate it, check its hooks, REST routes and settings page over
# HTTP, insert and edit its block in the editor with Playwright, and remove
# the plugin. scripts/examples/test-first-vertical.py lists every check.
#
# This one command does its own setup: it installs the pinned tools and
# libraries the build needs, compiles the wphx CLI from this checkout into a
# temporary directory, and removes that directory and the WordPress
# containers when it ends.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
package_root="${repository_root}/packages/cli"
temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
test_root="$(mktemp -d "${temporary_parent}/wordpresshx-first-vertical.XXXXXX")"
cleanup() {
  case "${test_root}" in
    "${temporary_parent}"/wordpresshx-first-vertical.*) rm -rf -- "${test_root}" ;;
    *) echo "refusing to remove unexpected first-vertical test path" >&2 ;;
  esac
}
trap cleanup EXIT

for command_name in docker git haxe haxelib lix node npm php python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "the first-vertical WordPress check requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null
docker compose version >/dev/null

lix_command="$(command -v lix)"
lix_haxe="$(cd "$(dirname "${lix_command}")" && pwd -P)/haxe"
if [[ ! -x "${lix_haxe}" ]] || [[ "$(cd "${package_root}" && "${lix_haxe}" --version)" != "4.3.7" ]]; then
  echo "the first-vertical WordPress check requires the Lix-scoped Haxe 4.3.7 shim" >&2
  exit 1
fi
# The libraries of the CLI, of the editor build (Gutenberg Genes profile), and
# of the server HXX build (tink_hxx), as in scripts/scaffold/test-production.sh.
for library_root in packages/cli packages/gutenberg packages/hxx; do
  (
    cd "${repository_root}/${library_root}"
    lix --silent download
  )
done
lix_haxelib="$(dirname "${lix_command}")/haxelib"
if [[ ! -f "$("${lix_haxelib}" libpath reflaxe:4.0.0-beta 2>/dev/null)haxelib.json" ]]; then
  echo "the first-vertical WordPress check requires: ${lix_haxelib} install reflaxe 4.0.0-beta" >&2
  exit 1
fi
# @wordpress/scripts bundles the editor script; the same tooling's playwright
# package drives the editor.
if [[ ! -f "${repository_root}/packages/gutenberg/build-tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js" ]] \
  || [[ ! -f "${repository_root}/packages/gutenberg/build-tooling/node_modules/playwright/package.json" ]]; then
  npm --prefix "${repository_root}/packages/gutenberg/build-tooling" ci --ignore-scripts --no-audit --no-fund
fi
bash "${repository_root}/scripts/php-quality/install.sh"

runtime="${test_root}/wphx"
mkdir -p "${runtime}"
(
  cd "${package_root}"
  "${lix_haxe}" profiles/wphx.hxml -js "${runtime}/index.js"
)
python3 "${package_root}/scripts/add-node-shebang.py" "${runtime}/index.js"
bash "${repository_root}/scripts/php-quality/expose-runtime.sh" "${runtime}"

python3 "${repository_root}/scripts/examples/test-first-vertical.py" "${runtime}"
echo "first-vertical WordPress check passed"
