#!/usr/bin/env bash
set -euo pipefail

# Install packages/gutenberg/build-tooling from its package-lock.json, unless a
# completed install of that exact lock is already there.
#
#   bash packages/gutenberg/scripts/install-build-tooling.sh          # dependencies only (npm ci --omit=dev), what wphx build needs
#   bash packages/gutenberg/scripts/install-build-tooling.sh --full   # devDependencies too, for the repository's checks
#
# After npm ci succeeds, the script writes node_modules/.wphx-installed-lock
# with the lock's SHA-256 digest and the install command. It runs npm ci again
# when that marker is missing (no install yet, or an install that stopped
# before it finished), when the lock changed, or when the installed set does
# not cover the one asked for. A complete install covers a dependencies-only
# request, so a checkout set up for the checks is not reinstalled by a build.
# `--root <directory>` installs another directory instead (the test uses it).

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
tooling_root="${package_root}/build-tooling"
mode="dependencies"
while (($# > 0)); do
  case "$1" in
    --full) mode="full" ;;
    --root)
      shift
      tooling_root="$1"
      ;;
    *)
      echo "usage: install-build-tooling.sh [--full] [--root <directory>]" >&2
      exit 2
      ;;
  esac
  shift
done

lock="${tooling_root}/package-lock.json"
marker="${tooling_root}/node_modules/.wphx-installed-lock"
lock_sha256="$(node -e '
const { createHash } = require("node:crypto");
const { readFileSync } = require("node:fs");
process.stdout.write(createHash("sha256").update(readFileSync(process.argv[1])).digest("hex"));
' "${lock}")"
if [[ "${mode}" == "full" ]]; then
  install_command="npm ci"
  install_arguments=(ci --ignore-scripts --no-audit --no-fund)
else
  install_command="npm ci --omit=dev"
  install_arguments=(ci --omit=dev --ignore-scripts --no-audit --no-fund)
fi

installed=""
if [[ -f "${marker}" ]]; then
  installed="$(cat "${marker}")"
fi
expected_full="package-lock.json sha256 ${lock_sha256}"$'\n'"npm ci"
expected_dependencies="package-lock.json sha256 ${lock_sha256}"$'\n'"npm ci --omit=dev"
if [[ "${installed}" == "${expected_full}" ]] \
  || { [[ "${mode}" == "dependencies" ]] && [[ "${installed}" == "${expected_dependencies}" ]]; }; then
  echo "Gutenberg build tooling is installed for this package-lock.json (${installed##*$'\n'}); nothing to do"
  exit 0
fi

if [[ -z "${installed}" ]]; then
  echo "Gutenberg build tooling: no completed install found; running ${install_command}"
else
  echo "Gutenberg build tooling: the install does not match this package-lock.json and '${install_command}'; running ${install_command}"
fi
# Without its marker, an install that stops part way is never taken for a
# complete one (npm ci also removes node_modules before it installs). A failed
# or stalled npm ci is tried again, three attempts in all (scripts/ci/fetch.sh).
rm -f "${marker}"
bash "${package_root}/../../scripts/ci/fetch.sh" npm --prefix "${tooling_root}" "${install_arguments[@]}"
mkdir -p "${tooling_root}/node_modules"
printf 'package-lock.json sha256 %s\n%s\n' "${lock_sha256}" "${install_command}" >"${marker}.tmp"
mv -f "${marker}.tmp" "${marker}"
