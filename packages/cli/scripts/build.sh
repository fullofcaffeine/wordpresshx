#!/usr/bin/env bash
set -euo pipefail

# Build the wphx command from this checkout:
#
#   npm --prefix packages/cli run build
#
# The result is packages/cli/build/wphx.js, the file that package.json names
# as the `wphx` bin, with the two directories wphx looks for next to its entry
# file linked beside it:
#
#   build/php-quality -> tooling/php-quality  (PHP quality gate of check/build)
#   build/browser-sdk -> this checkout        (editor and server HXX builds)
#
# The script first installs the pinned inputs that a plugin build needs: the
# Haxe libraries of packages/cli, packages/gutenberg and packages/hxx through
# Lix, reflaxe 4.0.0-beta, the Gutenberg build tooling, and the exact PHP
# quality tools. The result runs only from this checkout; it is not a package
# to publish. `npm link` in packages/cli puts `wphx` on PATH.

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
repository_root="$(cd "${package_root}/../.." && pwd -P)"
build_root="${package_root}/build"

for command_name in curl lix node npm php python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "building wphx requires ${command_name}" >&2
    exit 1
  fi
done
# The generated-file owner of `wphx build` accepts only this Node version
# (wordpresshx-sdk-plan.6.2 tracks a wider range).
if [[ "$(node --version)" != "v22.17.0" ]]; then
  echo "wphx requires Node 22.17.0; found $(node --version)" >&2
  exit 1
fi

lix_bin="$(cd "$(dirname "$(command -v lix)")" && pwd -P)"
lix_haxe="${lix_bin}/haxe"
lix_haxelib="${lix_bin}/haxelib"
if [[ ! -x "${lix_haxe}" ]] || [[ "$(cd "${package_root}" && "${lix_haxe}" --version 2>/dev/null)" != "4.3.7" ]]; then
  echo "building wphx requires Haxe 4.3.7 through Lix: run lix install haxe 4.3.7" >&2
  exit 1
fi

for library_root in packages/cli packages/gutenberg packages/hxx; do
  (
    cd "${repository_root}/${library_root}"
    lix --silent download
  )
done
# wphx looks reflaxe up with the haxelib next to the Lix shim.
if [[ ! -f "$("${lix_haxelib}" libpath reflaxe:4.0.0-beta 2>/dev/null)haxelib.json" ]]; then
  "${lix_haxelib}" install reflaxe 4.0.0-beta --always --quiet
fi
if [[ ! -f "${repository_root}/packages/gutenberg/build-tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js" ]]; then
  npm --prefix "${repository_root}/packages/gutenberg/build-tooling" ci --ignore-scripts --no-audit --no-fund
fi
bash "${repository_root}/scripts/php-quality/install.sh"

rm -rf -- "${build_root}"
mkdir -p "${build_root}"
(
  cd "${package_root}"
  "${lix_haxe}" profiles/wphx.hxml -js build/wphx.js
)
python3 "${package_root}/scripts/add-node-shebang.py" "${build_root}/wphx.js"
bash "${repository_root}/scripts/php-quality/expose-runtime.sh" "${build_root}"
bash "${repository_root}/scripts/scaffold/expose-browser-sdk.sh" "${build_root}"

echo "Built ${build_root#"${repository_root}/"}/wphx.js"
