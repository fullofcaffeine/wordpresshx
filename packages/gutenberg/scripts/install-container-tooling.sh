#!/usr/bin/env bash
set -euo pipefail

# Install packages/gutenberg/build-tooling's package-lock.json for the checks
# that run in the pinned Node container, once for all of them. Each check
# mounts the result read-only at /tooling/node_modules, so none can change what
# the next one gets. The install is made in that container, because npm picks
# packages for the platform it runs on. install-build-tooling.sh does nothing
# when a completed install of the same lock is already there.
#
# Prints the path of the installed node_modules folder; the rest goes to stderr.

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
repository_root="$(cd "${package_root}/../.." && pwd -P)"
node_image="docker.io/library/node@sha256:b04ce4ae4e95b522112c2e5c52f781471a5cbc3b594527bcddedee9bc48c03a0"
container_tooling="${package_root}/.container-tooling"

mkdir -p "${container_tooling}"
cp -f "${package_root}/build-tooling/package.json" "${container_tooling}/package.json"
cp -f "${package_root}/build-tooling/package-lock.json" "${container_tooling}/package-lock.json"
docker run --rm \
  --user "$(id -u):$(id -g)" \
  --tmpfs /tmp:rw,exec,nosuid,nodev \
  -e npm_config_cache=/tmp/npm-cache \
  -v "${repository_root}:/repo:ro" \
  -v "${container_tooling}:/tooling" \
  -w /tooling \
  "${node_image}" \
  sh -eu -c '
    test "$(node --version)" = "v22.17.0"
    test "$(npm --version)" = "10.9.2"
    bash /repo/packages/gutenberg/scripts/install-build-tooling.sh --full --root /tooling
  ' >&2
printf '%s\n' "${container_tooling}/node_modules"
