#!/usr/bin/env bash
set -euo pipefail

# The Gutenberg SDK's typed data store surface, without WordPress: the profile and
# dependency pins, formatting and the weak-type scan, two identical Genes
# compiles of the raw-SDK fixture in test/data-store-fixture and its reducer unit
# test, the negative fixtures,
# strict TypeScript and two @wordpress/scripts bundles. The example built from
# it with `wphx build`, examples/todo-data-store-lab, is installed from its ZIP and used in
# WordPress 7.0 by scripts/examples/test-editor-examples.sh.

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository_root="$(git -C "${package_root}" rev-parse --show-toplevel)"
node_image="docker.io/library/node@sha256:b04ce4ae4e95b522112c2e5c52f781471a5cbc3b594527bcddedee9bc48c03a0"

# --skip-wordpress is accepted for older callers and changes nothing: this
# script starts no WordPress.
if [[ "${1:-}" == "--skip-wordpress" ]]; then
  shift
fi
if (( $# != 0 )); then
  echo "usage: $0 [--skip-wordpress]" >&2
  exit 2
fi

for command_name in docker git haxe haxelib lix node npm python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "SDK-064 data-store gate requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null

lix_package_path="$(npm root --global)/lix/package.json"
lix_haxe="$(npm prefix --global)/bin/haxe"
if [[ ! -f "${lix_package_path}" ]] \
  || [[ ! -x "${lix_haxe}" ]] \
  || [[ "$(node -p 'require(process.argv[1]).version' "${lix_package_path}")" != "15.12.4" ]] \
  || [[ "$(lix --version)" != "15.12.2" ]]; then
  echo "SDK-064 gate requires npm package Lix 15.12.4 (CLI reports 15.12.2)" >&2
  exit 1
fi
if [[ "$(cd "${package_root}" && "${lix_haxe}" --version)" != "4.3.7" ]]; then
  echo "SDK-064 gate requires Lix-scoped Haxe 4.3.7" >&2
  exit 1
fi

lix_haxe_root="$(
  node -e '
    const os = require("node:os");
    const path = require("node:path");
    process.stdout.write(
      process.env.HAXE_ROOT ||
      process.env.HAXESHIM_ROOT ||
      path.join(os.homedir(), "haxe")
    );
  '
)"
haxe_library_cache="$(
  node -e '
    const os = require("node:os");
    const path = require("node:path");
    const haxeRoot =
      process.env.HAXE_ROOT ||
      process.env.HAXESHIM_ROOT ||
      path.join(os.homedir(), "haxe");
    process.stdout.write(
      process.env.HAXESHIM_LIBCACHE ||
      process.env.HAXE_LIBCACHE ||
      path.join(haxeRoot, "haxe_libraries")
    );
  '
)"
genes_root="$(python3 "${repository_root}/scripts/lib/genes_pin.py" source-root "${haxe_library_cache}")"
haxe_stdlib_root="${lix_haxe_root}/versions/4.3.7/std"

python3 "${package_root}/scripts/verify-dependency-lock.py" --metadata-only
python3 "${package_root}/scripts/verify-editor-profile.py" --metadata-only
python3 "${package_root}/scripts/verify-data-store-profile.py"
(
  cd "${package_root}"
  bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download
)
if [[ ! -f "${haxe_stdlib_root}/StdTypes.hx" ]] \
  || [[ ! -f "${genes_root}/genes/Register.hx" ]]; then
  echo "SDK-064 gate could not resolve the exact Lix source roots" >&2
  exit 1
fi

(
  cd "${repository_root}"
  haxelib run formatter --check \
    -s "${package_root}/src/wordpress/hx/gutenberg/data" \
    -s "${package_root}/test/data-store-fixture/src" \
    -s "${package_root}/test/data-store-fixture/test" \
    -s "${package_root}/test-negative-data-store"
)

weak_type_pattern='(^|[^[:alnum:]_])(Dynamic|Any|cast|Reflect|untyped)([^[:alnum:]_]|$)'
weak_type_roots=(
  "${package_root}/src/wordpress/hx/gutenberg/data"
  "${package_root}/test/data-store-fixture/src"
  "${package_root}/test/data-store-fixture/test"
  "${package_root}/test-negative-data-store"
)
if command -v rg >/dev/null 2>&1; then
  weak_type_search=(rg -n --glob '*.hx' "${weak_type_pattern}")
else
  weak_type_search=(grep -R -n -E --include='*.hx' "${weak_type_pattern}")
fi
if "${weak_type_search[@]}" "${weak_type_roots[@]}"; then
  echo "SDK-064 Haxe source contains a forbidden weak-type construct" >&2
  exit 1
fi

temporary_parent="${package_root}/.sdk064-tmp"
mkdir -p "${temporary_parent}"
build_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk064-build.XXXXXX")"
replay_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk064-replay.XXXXXX")"
tooling_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk064-tooling.XXXXXX")"
evidence_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk064-evidence.XXXXXX")"

cleanup() {
  for temporary_root in "${evidence_root}" "${tooling_root}" "${replay_root}" "${build_root}"; do
    case "${temporary_root}" in
      "${temporary_parent}"/wordpresshx-sdk064-*) rm -rf -- "${temporary_root}" || true ;;
      *) echo "refusing to remove unexpected SDK-064 path: ${temporary_root}" >&2 ;;
    esac
  done
  rmdir "${temporary_parent}" 2>/dev/null || true
}
trap cleanup EXIT

generate_root() {
  local output_root="$1"
  (
    cd "${package_root}"
    "${lix_haxe}" profiles/data-store-strict.hxml -js "${output_root}/editor.tsx"
    "${lix_haxe}" profiles/data-store-unit.hxml -js "${output_root}/unit.js"
  )
  cp -f "${package_root}/build-tooling/package.json" "${output_root}/package.json"
}

generate_root "${build_root}"
generate_root "${replay_root}"
cmp "${build_root}/unit.js" "${replay_root}/unit.js"
node "${build_root}/unit.js"
node "${replay_root}/unit.js"

expect_compile_failure() {
  local label="$1"
  local expected_diagnostic="$2"
  local output="${tooling_root}/negative-${label}.txt"
  if (
    cd "${package_root}"
    "${lix_haxe}" \
      profiles/hxx-common.hxml \
      -D wordpress_hx_browser_hxx_catalog=data-store \
      -cp "test-negative-data-store/${label}" \
      -main Main \
      -js "${tooling_root}/negative-${label}/editor.tsx"
  ) >"${output}" 2>&1; then
    echo "negative data-store fixture unexpectedly compiled: ${label}" >&2
    exit 1
  fi
  if ! grep -F -- "${expected_diagnostic}" "${output}" >/dev/null \
    || ! grep -F -- "test-negative-data-store/${label}/Main.hx" "${output}" >/dev/null; then
    echo "negative data-store fixture failed for the wrong reason: ${label}" >&2
    sed -n '1,140p' "${output}" >&2
    exit 1
  fi
}

expect_compile_failure invalid_store_key "WPX6401"
expect_compile_failure missing_action_type "WPX6405"
expect_compile_failure reducer_state_mismatch "WPX6403"
expect_compile_failure wrong_action "String should be _Main.CounterAction"

cp -f "${package_root}/build-tooling/package.json" "${tooling_root}/package.json"
cp -f "${package_root}/build-tooling/package-lock.json" "${tooling_root}/package-lock.json"
cp -f "${package_root}/build-tooling/webpack.config.cjs" "${tooling_root}/webpack.config.cjs"
cp -f "${package_root}/scripts/verify-data-store.mjs" "${tooling_root}/verify-data-store.mjs"

# Docker needs the mount point, also where a container gets /tooling read-only.
mkdir -p "${tooling_root}/node_modules"
container_modules="$(bash "${package_root}/scripts/install-container-tooling.sh")"
container_build_root="/repo/packages/gutenberg/.sdk064-tmp/$(basename "${build_root}")"
container_replay_root="/repo/packages/gutenberg/.sdk064-tmp/$(basename "${replay_root}")"
docker run --rm \
  --user "$(id -u):$(id -g)" \
  --tmpfs /tmp:rw,exec,nosuid,nodev \
  --mount "type=bind,src=${lix_haxe_root},dst=/haxe,readonly" \
  --mount "type=bind,src=${haxe_library_cache},dst=${haxe_library_cache},readonly" \
  --mount "type=bind,src=${haxe_stdlib_root},dst=${haxe_stdlib_root},readonly" \
  -v "${repository_root}:/repo:ro" \
  -v "${build_root}:${container_build_root}" \
  -v "${replay_root}:${container_replay_root}" \
  -v "${tooling_root}:/tooling" \
  -v "${container_modules}:/tooling/node_modules:ro" \
  -w /tooling \
  "${node_image}" \
  sh -eu -c '
    test "$(node --version)" = "v22.17.0"
    for root in "$1" "$2"; do
      ln -s /tooling/node_modules "${root}/node_modules"
      (
        cd "${root}"
        node /tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js \
          start editor.tsx --no-watch \
          --config /tooling/webpack.config.cjs \
          --output-path build/development
        node /tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js \
          build editor.tsx \
          --config /tooling/webpack.config.cjs \
          --output-path build/production
      )
    done
    node /tooling/verify-data-store.mjs \
      /repo/packages/gutenberg "$1" "$2" /tooling
  ' _ "${container_build_root}" "${container_replay_root}"

# The plugin, its WordPress 7.0 install from the ZIP and the Playwright checks
# are the wphx-built example's: scripts/examples/test-editor-examples.sh.

echo "SDK-064 typed WordPress data-store gate passed"
