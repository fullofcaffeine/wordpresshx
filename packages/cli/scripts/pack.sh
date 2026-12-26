#!/usr/bin/env bash
set -euo pipefail

# Make the npm package of wphx, from the wphx that `npm run build` built:
#
#   bash packages/cli/scripts/pack.sh <folder>
#
# It writes the package file to <folder> and prints its path. Unlike the build,
# which runs only from its checkout, the package runs on any computer after
# `wphx setup`. It has the files of this repository that a build of a project
# reads: the compiled wphx, and below build/browser-sdk the Haxe sources, the
# library pins and the bundler's configuration and lock. It has no tool of
# another project: `wphx setup` downloads those (SetupCommand.hx).
#
# Nothing here publishes; package.json stays "private".

if (($# != 1)) || [[ ! -d "$1" ]]; then
  echo "usage: pack.sh <existing folder for the package>" >&2
  exit 2
fi
destination="$(cd "$1" && pwd -P)"
package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
repository_root="$(cd "${package_root}/../.." && pwd -P)"
if [[ ! -f "${package_root}/build/wphx.js" ]]; then
  echo "build wphx first: npm --prefix packages/cli run build" >&2
  exit 1
fi

temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
stage="$(mktemp -d "${temporary_parent}/wordpresshx-package.XXXXXX")"
trap 'rm -rf -- "${stage}"' EXIT

mkdir -p "${stage}/build/browser-sdk"
# build/ without its two links into the checkout.
(cd "${package_root}" && find build -type f -print0 | tar -cf - --null -T -) | tar -xf - -C "${stage}"
# Tracked files only, so that nothing else in a work folder gets into the package.
(
  cd "${repository_root}"
  git ls-files -z -- \
    compiler/reflaxe.php/src \
    packages/build/src \
    packages/gutenberg/.haxerc \
    packages/gutenberg/build-tooling/package.json \
    packages/gutenberg/build-tooling/package-lock.json \
    packages/gutenberg/build-tooling/webpack.config.cjs \
    packages/gutenberg/haxe_libraries \
    packages/gutenberg/profiles/hxx-common.hxml \
    packages/gutenberg/src \
    packages/hxx/.haxerc \
    packages/hxx/haxe_libraries \
    packages/hxx/src \
    | tar -cf - --null -T -
) | tar -xf - -C "${stage}/build/browser-sdk"
cp -f "${repository_root}/LICENSE" "${stage}/LICENSE"
# The build script and the trace-only wphx-sdk command belong to the checkout.
node -e '
const { readFileSync, writeFileSync } = require("node:fs");
const manifest = JSON.parse(readFileSync(process.argv[1], "utf8"));
delete manifest.scripts;
manifest.bin = { wphx: manifest.bin.wphx };
writeFileSync(process.argv[2], JSON.stringify(manifest, null, 2) + "\n");
' "${package_root}/package.json" "${stage}/package.json"

name="$(cd "${stage}" && npm pack --silent --ignore-scripts --pack-destination "${destination}")"
echo "${destination}/${name}"
