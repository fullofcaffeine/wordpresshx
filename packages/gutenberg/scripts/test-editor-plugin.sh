#!/usr/bin/env bash
set -euo pipefail

# The Gutenberg SDK's typed editor plugin surface, without WordPress: the profile and
# dependency pins, formatting and the weak-type scan, two identical Genes
# compiles of the raw-SDK fixture in test/editor-plugin-fixture, the negative fixtures,
# strict TypeScript and two @wordpress/scripts bundles. The example built from
# it with `wphx build`, examples/editor-sidebar, is installed from its ZIP and used in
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
    echo "SDK-063 editor gate requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null

lix_package_path="$(npm root --global)/lix/package.json"
lix_haxe="$(npm prefix --global)/bin/haxe"
if [[ ! -f "${lix_package_path}" ]] \
  || [[ ! -x "${lix_haxe}" ]] \
  || [[ "$(node -p 'require(process.argv[1]).version' "${lix_package_path}")" != "15.12.4" ]] \
  || [[ "$(lix --version)" != "15.12.2" ]] \
  || [[ "$(basename "$(realpath "${lix_haxe}")")" != "haxeshim.js" ]]; then
  echo "SDK-063 editor gate requires npm package Lix 15.12.4 (CLI reports 15.12.2)" >&2
  exit 1
fi
if [[ "$(cd "${package_root}" && "${lix_haxe}" --version)" != "4.3.7" ]]; then
  echo "SDK-063 editor gate requires Lix-scoped Haxe 4.3.7" >&2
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
python3 "${package_root}/scripts/verify-editor-profile.py"
(
  cd "${package_root}"
  bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download
)
if [[ ! -f "${haxe_stdlib_root}/StdTypes.hx" ]] \
  || [[ ! -f "${genes_root}/genes/Register.hx" ]]; then
  echo "SDK-063 editor gate could not resolve the exact Lix Haxe source root" >&2
  echo "expected Haxe root: ${lix_haxe_root}" >&2
  echo "expected Genes root: ${genes_root}" >&2
  exit 1
fi
(
  cd "${repository_root}"
  haxelib run formatter --check \
    -s "${package_root}/src/wordpress/hx/gutenberg/editor" \
    -s "${package_root}/src/wordpress/hx/gutenberg/components/PanelBody.hx" \
    -s "${package_root}/src/wordpress/hx/gutenberg/components/PanelBodyProps.hx" \
    -s "${package_root}/src/wordpress/hx/gutenberg/components/ToggleControl.hx" \
    -s "${package_root}/src/wordpress/hx/gutenberg/components/ToggleControlProps.hx" \
    -s "${package_root}/src/wordpress/hx/gutenberg/components/SelectControl.hx" \
    -s "${package_root}/src/wordpress/hx/gutenberg/components/SelectControlProps.hx" \
    -s "${package_root}/src/wordpress/hx/gutenberg/components/TextControl.hx" \
    -s "${package_root}/src/wordpress/hx/gutenberg/components/TextControlProps.hx" \
    -s "${package_root}/src/wordpress/hx/gutenberg/hxx/_internal/BrowserHxxProfile.hx" \
    -s "${package_root}/test/editor-plugin-fixture/src" \
    -s "${package_root}/test-negative-editor"
)

weak_type_guard="${repository_root}/scripts/lint/haxe-weak-type-guard.py"
python3 "${weak_type_guard}" --self-test
python3 "${weak_type_guard}" \
  "${repository_root}/packages/hxx/src" \
  "${package_root}/src" \
  "${package_root}/test/editor-plugin-fixture/src" \
  "${package_root}/test-negative-editor"

temporary_parent="${package_root}/.sdk063-tmp"
mkdir -p "${temporary_parent}"
build_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk063-build.XXXXXX")"
replay_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk063-replay.XXXXXX")"
tooling_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk063-tooling.XXXXXX")"
evidence_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk063-evidence.XXXXXX")"

cleanup() {
  for temporary_root in "${evidence_root}" "${tooling_root}" "${replay_root}" "${build_root}"; do
    case "${temporary_root}" in
      "${temporary_parent}"/wordpresshx-sdk063-*) rm -rf -- "${temporary_root}" || true ;;
      *) echo "refusing to remove unexpected SDK-063 temporary path: ${temporary_root}" >&2 ;;
    esac
  done
  rmdir "${temporary_parent}" 2>/dev/null || true
}
trap cleanup EXIT

generate_root() {
  local output_root="$1"
  (
    cd "${package_root}"
    "${lix_haxe}" profiles/editor-plugin-strict.hxml -js "${output_root}/editor.tsx"
  )
  cp -f "${package_root}/build-tooling/package.json" "${output_root}/package.json"
}

generate_root "${build_root}"
generate_root "${replay_root}"

expect_compile_failure() {
  local label="$1"
  local expected_diagnostic="$2"
  local output="${tooling_root}/negative-${label}.txt"
  if (
    cd "${package_root}"
    "${lix_haxe}" \
      profiles/hxx-common.hxml \
      -D wordpress_hx_browser_hxx_catalog=editor-plugin \
      -cp "test-negative-editor/${label}" \
      -main Main \
      -js "${tooling_root}/negative-${label}/editor.tsx"
  ) >"${output}" 2>&1; then
    echo "negative editor fixture unexpectedly compiled: ${label}" >&2
    exit 1
  fi
  if ! grep -F -- "${expected_diagnostic}" "${output}" >/dev/null \
    || ! grep -F -- "test-negative-editor/${label}/Main.hx" "${output}" >/dev/null; then
    echo "negative editor fixture failed for the wrong reason: ${label}" >&2
    sed -n '1,140p' "${output}" >&2
    exit 1
  fi
}

expect_compile_failure invalid_plugin_name "WPX6301"
# Edits copy a partial record into a plain object. Only optional data fields survive that contract.
expect_compile_failure meta_class "WPX6306"
expect_compile_failure meta_abstract "WPX6306"
expect_compile_failure meta_required "WPX6306"
expect_compile_failure missing_sidebar_title "WPX3216"
expect_compile_failure private_component "WPX3207"
expect_compile_failure wrong_identity_kind "PluginName"
# The admitted TextControl requires its 40px size (WordPress 7.0 warns without
# it), a String value and only its curated props; a document settings panel
# requires a title, the header that opens it.
expect_compile_failure text_control_missing_size "WPX3216: <TextControl> is missing required prop __next40pxDefaultSize:Bool."
expect_compile_failure text_control_wrong_value "Int should be String"
expect_compile_failure text_control_unknown_prop "WPX3226: unknown prop placeholder on <TextControl>."
# A SelectControl offers the choices it is given: without them, or with a choice without its text, it does not compile.
expect_compile_failure select_control_missing_options "WPX3216: <SelectControl> is missing required prop options"
expect_compile_failure select_control_option_without_label "Object requires field label"
expect_compile_failure document_panel_missing_title "WPX3216: <PluginDocumentSettingPanel> is missing required prop title:String."

cp -f "${package_root}/build-tooling/package.json" "${tooling_root}/package.json"
cp -f "${package_root}/build-tooling/package-lock.json" "${tooling_root}/package-lock.json"
cp -f "${package_root}/build-tooling/webpack.config.cjs" "${tooling_root}/webpack.config.cjs"
cp -f "${package_root}/scripts/verify-editor.mjs" "${tooling_root}/verify-editor.mjs"

# Docker needs the mount point, also where a container gets /tooling read-only.
mkdir -p "${tooling_root}/node_modules"
container_modules="$(bash "${package_root}/scripts/install-container-tooling.sh")"
container_build_root="/repo/packages/gutenberg/.sdk063-tmp/$(basename "${build_root}")"
container_replay_root="/repo/packages/gutenberg/.sdk063-tmp/$(basename "${replay_root}")"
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
    node /tooling/verify-editor.mjs \
      /repo/packages/gutenberg "$1" "$2" /tooling
  ' _ "${container_build_root}" "${container_replay_root}"

# The plugin, its WordPress 7.0 install from the ZIP and the Playwright checks
# are the wphx-built example's: scripts/examples/test-editor-examples.sh.

echo "SDK-063 typed Gutenberg editor plugin gate passed"
