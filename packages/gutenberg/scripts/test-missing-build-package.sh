#!/usr/bin/env bash
set -euo pipefail

# wphx installs packages/gutenberg/build-tooling with `npm ci --omit=dev`, so
# only its "dependencies" are installed. Webpack loads most WordPress packages
# from WordPress, but bundles any other package that generated code imports.
# When such a package is not installed, the build must fail and name the
# package and the fix (build-tooling/webpack.config.cjs adds that error).
#
# This check bundles a file that imports two packages that are not installed
# (one the manifest lists under "devDependencies" and one it does not list) and
# a missing file of an installed package, webpack. It runs the build tooling's
# own @wordpress/scripts with a copy of its webpack configuration next to a
# manifest that lists the first package, and expects the build to fail with one
# error for each missing package and none that blames webpack. It needs the
# build tooling installed, with or without its devDependencies.

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tooling="${package_root}/build-tooling"
wp_scripts="${tooling}/node_modules/@wordpress/scripts/bin/wp-scripts.js"
if [[ ! -f "${wp_scripts}" ]]; then
  echo "install the Gutenberg build tooling first: bash packages/gutenberg/scripts/install-build-tooling.sh" >&2
  exit 1
fi

temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
work="$(mktemp -d "${temporary_parent}/wordpresshx-missing-build-package.XXXXXX")"
cleanup() {
  case "${work}" in
    "${temporary_parent}"/wordpresshx-missing-build-package.*) rm -rf -- "${work}" ;;
    *) echo "refusing to remove unexpected temporary path: ${work}" >&2 ;;
  esac
}
trap cleanup EXIT

mkdir -p "${work}/tooling" "${work}/project"
cp -f "${tooling}/webpack.config.cjs" "${work}/tooling/webpack.config.cjs"
node -e '
const fs = require("node:fs");
const manifest = JSON.parse(fs.readFileSync(process.argv[1], "utf8"));
manifest.devDependencies = { ...manifest.devDependencies, "wphx-probe-dev-only": "1.0.0" };
fs.writeFileSync(process.argv[2], JSON.stringify(manifest, null, 2) + "\n");
' "${tooling}/package.json" "${work}/tooling/package.json"
cp -f "${tooling}/package.json" "${work}/project/package.json"
ln -s "${tooling}/node_modules" "${work}/project/node_modules"
cat >"${work}/project/probe.tsx" <<'TSX'
import devOnly from "wphx-probe-dev-only";
import { unlisted } from "@wphx-probe/unlisted/part";
import absent from "webpack/wphx-probe-no-such-file";

export const probe: Array<unknown> = [devOnly, unlisted, absent];
TSX

output="${work}/build-output.txt"
set +e
(
  cd "${work}/project"
  node "${wp_scripts}" build probe.tsx \
    --config "${work}/tooling/webpack.config.cjs" \
    --output-path "${work}/project/build"
) >"${output}" 2>&1
status=$?
set -e

fail() {
  echo "missing build package check: $1" >&2
  cat "${output}" >&2
  exit 1
}
if ((status == 0)); then
  fail "the build of a file that imports packages which are not installed succeeded"
fi
for expected in \
  'the bundle imports "wphx-probe-dev-only", which is not installed' \
  'move "wphx-probe-dev-only" from "devDependencies" to "dependencies" in packages/gutenberg/build-tooling/package.json' \
  'the bundle imports "@wphx-probe/unlisted", which is not installed' \
  'add "@wphx-probe/unlisted" to "dependencies" in packages/gutenberg/build-tooling/package.json'; do
  if ! grep -Fq -- "${expected}" "${output}"; then
    fail "the build output does not say: ${expected}"
  fi
done
if ! grep -Fq "Can't resolve 'webpack/wphx-probe-no-such-file'" "${output}"; then
  fail "webpack did not report the missing file of the installed webpack package"
fi
if grep -Fq 'the bundle imports "webpack"' "${output}"; then
  fail "the build blamed the installed webpack package for a missing file inside it"
fi
if [[ "$(grep -c 'WordPressHx build tooling: the bundle imports' "${output}")" != "2" ]]; then
  fail "expected exactly one error for each of the two missing packages"
fi
echo "missing build package check passed: the failed build names each missing package and says to list it under dependencies, and does not blame an installed package for a missing file"
