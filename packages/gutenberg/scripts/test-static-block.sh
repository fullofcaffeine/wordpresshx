#!/usr/bin/env bash
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository_root="$(git -C "${package_root}" rev-parse --show-toplevel)"
profile_path="${package_root}/src/wordpress/hx/gutenberg/profile/wp70-release.block-metadata.json"
node_image="docker.io/library/node@sha256:b04ce4ae4e95b522112c2e5c52f781471a5cbc3b594527bcddedee9bc48c03a0"
skip_wordpress=false

if [[ "${1:-}" == "--skip-wordpress" ]]; then
  skip_wordpress=true
  shift
fi
if (( $# != 0 )); then
  echo "usage: $0 [--skip-wordpress]" >&2
  exit 2
fi

for command_name in git haxe haxelib lix node npm python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "SDK-061 static block gate requires ${command_name}" >&2
    exit 1
  fi
done

docker_ready=false
if command -v docker >/dev/null 2>&1 && python3 - <<'PY'
import subprocess
import sys

try:
    result = subprocess.run(
        ["docker", "info"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=10,
        check=False,
    )
except (OSError, subprocess.TimeoutExpired):
    raise SystemExit(1)
raise SystemExit(result.returncode)
PY
then
  docker_ready=true
fi

local_node_bin=""
if [[ "${docker_ready}" != "true" ]]; then
  if [[ "${skip_wordpress}" != "true" ]]; then
    echo "SDK-061 real WordPress proof requires a responsive Docker daemon" >&2
    exit 1
  fi
  node_home="$(node -p 'require("node:os").homedir()')"
  local_node_bin="$(dirname "$(command -v node)")"
  if [[ "$(PATH="${local_node_bin}:${PATH}" node --version)" != "v22.17.0" ]] \
    || [[ "$(PATH="${local_node_bin}:${PATH}" npm --version)" != "10.9.2" ]]; then
    local_node_bin="${NVM_DIR:-${node_home}/.nvm}/versions/node/v22.17.0/bin"
  fi
  if [[ ! -x "${local_node_bin}/node" ]] \
    || [[ "$(PATH="${local_node_bin}:${PATH}" node --version)" != "v22.17.0" ]] \
    || [[ "$(PATH="${local_node_bin}:${PATH}" npm --version)" != "10.9.2" ]]; then
    echo "SDK-061 local fallback requires Node 22.17.0 and npm 10.9.2" >&2
    exit 1
  fi
  if [[ ! -f "${package_root}/build-tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js" ]] \
    || ! PATH="${local_node_bin}:${PATH}" npm \
      --prefix "${package_root}/build-tooling" \
      ls --depth=0 --omit=optional >/dev/null; then
    echo "SDK-061 local fallback requires the complete build tooling, devDependencies included: bash packages/gutenberg/scripts/install-build-tooling.sh --full" >&2
    exit 1
  fi
fi

lix_package_path="$(npm root --global)/lix/package.json"
lix_haxe="$(npm prefix --global)/bin/haxe"
if [[ ! -f "${lix_package_path}" ]] \
  || [[ ! -x "${lix_haxe}" ]] \
  || [[ "$(node -p 'require(process.argv[1]).version' "${lix_package_path}")" != "15.12.4" ]] \
  || [[ "$(lix --version)" != "15.12.2" ]] \
  || [[ "$(basename "$(realpath "${lix_haxe}")")" != "haxeshim.js" ]]; then
  echo "SDK-061 requires npm package Lix 15.12.4 (CLI reports 15.12.2)" >&2
  exit 1
fi
if [[ "$(cd "${package_root}" && "${lix_haxe}" --version)" != "4.3.7" ]]; then
  echo "SDK-061 requires Lix-scoped Haxe 4.3.7" >&2
  exit 1
fi
lix_haxe_root="$(node -e '
  const os = require("node:os");
  const path = require("node:path");
  process.stdout.write(
    process.env.HAXE_ROOT ||
    process.env.HAXESHIM_ROOT ||
    path.join(os.homedir(), "haxe")
  );
')"
haxe_stdlib_root="${lix_haxe_root}/versions/4.3.7/std"

python3 "${package_root}/scripts/verify-dependency-lock.py" --metadata-only
python3 "${package_root}/scripts/verify-static-block-profile.py"
(
  cd "${package_root}"
  bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download
)
if [[ ! -f "${haxe_stdlib_root}/StdTypes.hx" ]]; then
  echo "SDK-061 could not resolve the exact Haxe standard library" >&2
  exit 1
fi

haxelib run formatter --check \
  -s "${package_root}/src/wordpress/hx/gutenberg/block" \
  -s "${package_root}/test/static-block-fixture/src" \
  -s "${package_root}/test/dynamic-block-fixture/src" \
  -s "${package_root}/test/attribute-initializer-fixture/src" \
  -s "${package_root}/test/toggle-control-fixture/src" \
  -s "${package_root}/test-negative-static-block"

weak_type_guard="${repository_root}/scripts/lint/haxe-weak-type-guard.py"
python3 "${weak_type_guard}" --self-test
python3 "${weak_type_guard}" \
  "${repository_root}/packages/hxx/src" \
  "${repository_root}/packages/build/src" \
  "${package_root}/src" \
  "${package_root}/test/static-block-fixture/src" \
  "${package_root}/test/dynamic-block-fixture/src" \
  "${package_root}/test/attribute-initializer-fixture/src" \
  "${package_root}/test/toggle-control-fixture/src" \
  "${package_root}/test-negative-static-block"

temporary_parent="${package_root}/.sdk061-tmp"
mkdir -p "${temporary_parent}"
build_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-build.XXXXXX")"
replay_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-replay.XXXXXX")"
tooling_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-tooling.XXXXXX")"
evidence_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-evidence.XXXXXX")"
negative_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-negative.XXXXXX")"

cleanup() {
  for temporary_root in "${negative_root}" "${evidence_root}" "${tooling_root}" "${replay_root}" "${build_root}"; do
    case "${temporary_root}" in
      "${temporary_parent}"/wordpresshx-sdk061-*) rm -rf -- "${temporary_root}" || true ;;
      *) echo "refusing unexpected SDK-061 temporary path: ${temporary_root}" >&2 ;;
    esac
  done
  rmdir "${temporary_parent}" 2>/dev/null || true
}
trap cleanup EXIT

generate_browser() {
  local output_root="$1"
  (
    cd "${package_root}"
    "${lix_haxe}" profiles/static-block-strict.hxml \
      -D "wordpress_hx_static_block_plan=${output_root}/static-block-plan.json" \
      -js "${output_root}/editor.tsx"
  )
  cp -f "${package_root}/build-tooling/package.json" "${output_root}/package.json"
  cp -f "${package_root}/test/static-block-runtime/setup.d.ts" "${output_root}/setup.d.ts"
}

generate_browser "${build_root}"
generate_browser "${replay_root}"

# usage: expect_compile_failure <fixture> <diagnostic> [extra Haxe arguments...]
expect_compile_failure() {
  local fixture="$1"
  local diagnostic="$2"
  shift 2
  local output="${negative_root}/${fixture}.txt"
  local plan="${negative_root}/${fixture}.json"
  if (
    cd "${package_root}"
    "${lix_haxe}" \
      profiles/hxx-common.hxml \
      -cp ../build/src \
      -D wordpress_hx_browser_hxx_catalog=static-block \
      -cp "test-negative-static-block/${fixture}" \
      -cp test/static-block-fixture/src \
      -main Main \
      -D "wordpress_hx_static_block_plan=${plan}" \
      "$@" \
      -js "${negative_root}/${fixture}.tsx"
  ) >"${output}" 2>&1; then
    echo "negative static block fixture unexpectedly compiled: ${fixture}" >&2
    exit 1
  fi
  if ! grep -F -- "${diagnostic}" "${output}" >/dev/null \
    || ! grep -F -- "test-negative-static-block/${fixture}/Main.hx" "${output}" >/dev/null; then
    echo "negative static block fixture failed for the wrong reason: ${fixture}" >&2
    sed -n '1,140p' "${output}" >&2
    exit 1
  fi
}

expect_compile_failure wrong_edit WPX6112
expect_compile_failure wrong_update_type WPX6103
expect_compile_failure save_update WPX6101
expect_compile_failure wrong_migrate WPX6116
expect_compile_failure missing_default "test-negative-static-block/missing_default/Main.hx:5: characters 2-30 : WPX6105: static block attribute message has no default; initialize the field, as in \`public final message = ...;\`, or, where Haxe allows no initializer, add @:wpDefault(...)."
expect_compile_failure spoof_deprecation WPX6114
expect_compile_failure missing_title WPX6110
expect_compile_failure string_category WPX6027
expect_compile_failure leading_digit_name WPX6111

# EditAttributes.set with an object literal checks each field like the
# selector form; each diagnostic is pinned to the line and columns it names.
expect_compile_failure update_unknown_field "test-negative-static-block/update_unknown_field/Main.hx:14: characters 103-107 : WPX6102: sdk061.fixture.CalloutAttributes has no public attribute field mesage."
expect_compile_failure update_wrong_field_type "test-negative-static-block/update_wrong_field_type/Main.hx:14: characters 104-106 : WPX6103: attribute message expects String, found Int."
expect_compile_failure update_without_value "test-negative-static-block/update_without_value/Main.hx:14: characters 79-107 : WPX6102: a selector update takes one value, as in EditAttributes.set(props, attributes -> attributes.message, value), or use an object literal: EditAttributes.set(props, {message: value})."
expect_compile_failure update_extra_value "test-negative-static-block/update_extra_value/Main.hx:14: characters 96-102 : WPX6102: an object-literal attribute update takes no value argument; put each attribute in the object."
expect_compile_failure update_not_literal "test-negative-static-block/update_not_literal/Main.hx:14: characters 113-119 : WPX6102: EditAttributes.set takes an object literal written in the call, as in EditAttributes.set(props, {count: 1}), or a field selector and a value, as in EditAttributes.set(props, attributes -> attributes.count, 1)."
# Values that Haxe's loose unification would let through: null, a value of
# the dynamic type (from haxe.Json.parse), and an abstract that converts only
# through @:to. WordPress would store them as they are.
expect_compile_failure update_null "test-negative-static-block/update_null/Main.hx:14: characters 104-108 : WPX6103: attribute message expects String, found null."
expect_compile_failure update_dynamic_value "test-negative-static-block/update_dynamic_value/Main.hx:14: characters 89-110 : WPX6103: attribute message expects String, found Dynamic."
expect_compile_failure update_abstract_conversion "test-negative-static-block/update_abstract_conversion/Main.hx:25: characters 89-101 : WPX6103: attribute message expects String, found Label."
# The same values where the value ends with them: a type check, (x : T),
# types as T, and a conditional, a switch or a block takes the type of one
# value, so each value it can end with is checked, and each item of an array
# literal or an array comprehension.
expect_compile_failure update_checked_null "test-negative-static-block/update_checked_null/Main.hx:14: characters 105-109 : WPX6103: attribute message expects String, found null."
expect_compile_failure update_checked_dynamic_value "test-negative-static-block/update_checked_dynamic_value/Main.hx:14: characters 90-111 : WPX6103: attribute message expects String, found Dynamic."
expect_compile_failure update_checked_meta "test-negative-static-block/update_checked_meta/Main.hx:14: characters 98-119 : WPX6103: attribute message expects String, found Dynamic."
expect_compile_failure update_checked_selector "test-negative-static-block/update_checked_selector/Main.hx:14: characters 115-119 : WPX6103: attribute message expects String, found null."
expect_compile_failure update_checked_abstract "test-negative-static-block/update_checked_abstract/Main.hx:25: characters 90-102 : WPX6103: attribute message expects String, found Label."
expect_compile_failure update_checked_branch "test-negative-static-block/update_checked_branch/Main.hx:14: characters 108-129 : WPX6103: attribute message expects String, found Dynamic."
expect_compile_failure update_checked_case "test-negative-static-block/update_checked_case/Main.hx:14: characters 128-149 : WPX6103: attribute message expects String, found Dynamic."
expect_compile_failure update_checked_block "test-negative-static-block/update_checked_block/Main.hx:14: characters 129-150 : WPX6103: attribute message expects String, found Dynamic."
expect_compile_failure update_branch_dynamic_value "test-negative-static-block/update_branch_dynamic_value/Main.hx:14: characters 102-123 : WPX6103: attribute message expects String, found Dynamic."
expect_compile_failure update_array_item_null "test-negative-static-block/update_array_item_null/Main.hx:22: characters 102-106 : WPX6103: an item of attribute tags expects String, found null."
expect_compile_failure update_comprehension_item "test-negative-static-block/update_comprehension_item/Main.hx:22: characters 120-140 : WPX6103: an item of attribute tags expects String, found Dynamic."
# `??` takes its right side where the left is null, so only a null on the
# right is refused; a value of unknown type takes the type the call expects;
# an inline @:to conversion is refused like a call; Array<Null<String>> may
# hold null items (the fixture's [1, 2] for an Array<Float> is accepted).
expect_compile_failure update_null_coalescing "test-negative-static-block/update_null_coalescing/Main.hx:14: characters 120-124 : WPX6103: attribute message expects String, found null."
expect_compile_failure update_unknown_type "test-negative-static-block/update_unknown_type/Main.hx:14: characters 89-94 : WPX6103: attribute message expects String, found a value of unknown type."
expect_compile_failure update_checked_inline_conversion "test-negative-static-block/update_checked_inline_conversion/Main.hx:25: characters 90-102 : WPX6103: attribute message expects String, found Label."
expect_compile_failure update_nullable_items "test-negative-static-block/update_nullable_items/Main.hx:27: characters 99-104 : WPX6103: attribute tags expects Array<String>, found Array<Null<String>>."
# A local that the value declares with a value of unknown type, and an array
# that a block fills without an array comprehension, are checked by type.
expect_compile_failure update_unknown_local "test-negative-static-block/update_unknown_local/Main.hx:14: characters 111-116 : WPX6103: attribute message expects String, found a value of unknown type."
expect_compile_failure update_block_array "test-negative-static-block/update_block_array/Main.hx:22: characters 130-139 : WPX6103: attribute tags expects Array<String>, found Array<Null<String>>."
# The editor would store a Haxe enum value instead of its @:wpValue string.
expect_compile_failure update_enum_attribute "test-negative-static-block/update_enum_attribute/Main.hx:22: characters 83-90 : WPX6106: EditAttributes.set cannot write the enum attribute tone yet: the editor would store the Haxe enum value, not its @:wpValue string."

# DynamicBlock.register: the browser half of a dynamic block. The server
# render function is declared and checked by WordPress.plugin
# (scripts/scaffold/test-plugin-dynamic-block.py).
dynamic_arguments=(-cp test/dynamic-block-fixture/src)
expect_compile_failure dynamic_source_attribute "WPX6121: dynamic block attribute title cannot use @:wpSource" "${dynamic_arguments[@]}"
expect_compile_failure dynamic_float_attribute "WPX6121: dynamic block attribute ratio must be String, Int, or Bool" "${dynamic_arguments[@]}"
expect_compile_failure dynamic_with_save "WPX6120: unknown field save." "${dynamic_arguments[@]}"

# A field initializer gives an attribute's type and default; it must be a
# literal of a supported type, and @:wpDefault on the same field is an error.
expect_compile_failure initializer_not_literal "test-negative-static-block/initializer_not_literal/Main.hx:8: characters 25-31 : WPX6019: the initializer of block attribute minutes must be a literal or an inline constant: a string, number, Bool, enum constructor, or array of strings, numbers or Bools" "${dynamic_arguments[@]}"
expect_compile_failure initializer_infinite "test-negative-static-block/initializer_infinite/Main.hx:8: characters 24-29 : WPX6019: the initializer of block attribute factor is 1e309, which is not a finite number" "${dynamic_arguments[@]}"
expect_compile_failure initializer_unsupported_type "test-negative-static-block/initializer_unsupported_type/Main.hx:8: characters 2-37 : WPX6015: unsupported class block attribute type EReg" "${dynamic_arguments[@]}"
expect_compile_failure initializer_and_default "test-negative-static-block/initializer_and_default/Main.hx:8: characters 2-13 : WPX6017: attribute title has an initializer and @:wpDefault; remove @:wpDefault, the initializer is the default" "${dynamic_arguments[@]}"

# Every kind of attribute an initializer can declare, and a two-field
# object-literal update, against test/expected/attribute-initializers.json,
# which is written by hand from test/attribute-initializer-fixture.
initializer_root="${negative_root}/initializers"
mkdir -p "${initializer_root}"
(
  cd "${package_root}"
  "${lix_haxe}" \
    profiles/hxx-common.hxml \
    -cp ../build/src \
    -D wordpress_hx_browser_hxx_catalog=static-block \
    -cp test/attribute-initializer-fixture/src \
    -main initializers.Main \
    -D "wordpress_hx_static_block_plan=${initializer_root}/static-block-plan.json" \
    -js "${initializer_root}/editor.tsx"
) >"${initializer_root}.txt" 2>&1 || {
  echo "the attribute initializer fixture did not compile" >&2
  sed -n '1,140p' "${initializer_root}.txt" >&2
  exit 1
}
python3 - "${initializer_root}" "${package_root}/test/expected/attribute-initializers.json" <<'PY'
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
expected = json.loads(Path(sys.argv[2]).read_text())
plan = json.loads((root / "static-block-plan.json").read_text())
# Compared as canonical JSON text: Python's == takes False for 0 and 2.0 for 2.
actual = json.dumps([block["attributes"] for block in plan["blocks"]], sort_keys=True)
assert actual == json.dumps([expected["attributes"]], sort_keys=True), actual
editor = (root / "initializers/Main.tsx").read_text()
assert expected["editUpdate"] in editor, editor
PY

# The static-block catalog admits ToggleControl, the WordPress switch for a
# Bool attribute, with the props ToggleControlProps binds. The fixture's edit
# view compiles with this catalog alone, and its TSX equals the golden
# test/expected/toggle-control/RecipeEditor.tsx, checked by hand against
# ToggleControl's documented use: the native named import from
# @wordpress/components, the authored props, and onChange taking a boolean.
toggle_arguments=(-cp test/toggle-control-fixture/src)
toggle_root="${negative_root}/toggle-control"
mkdir -p "${toggle_root}"
(
  cd "${package_root}"
  "${lix_haxe}" \
    profiles/hxx-common.hxml \
    -cp ../build/src \
    -D wordpress_hx_browser_hxx_catalog=static-block \
    "${toggle_arguments[@]}" \
    -main toggle.Main \
    -D "wordpress_hx_static_block_plan=${toggle_root}/static-block-plan.json" \
    -js "${toggle_root}/editor.tsx"
) >"${toggle_root}.txt" 2>&1 || {
  echo "the ToggleControl fixture did not compile" >&2
  sed -n '1,140p' "${toggle_root}.txt" >&2
  exit 1
}
if ! diff -u "${package_root}/test/expected/toggle-control/RecipeEditor.tsx" "${toggle_root}/toggle/RecipeEditor.tsx"; then
  echo "the ToggleControl edit view's TSX differs from test/expected/toggle-control/RecipeEditor.tsx" >&2
  exit 1
fi
# Each value is checked against its prop's type, a required prop (label and
# onChange, as upstream) must be given, and a prop that ToggleControlProps
# does not bind is refused.
expect_compile_failure toggle_missing_label "test-negative-static-block/toggle_missing_label/Main.hx:13: characters 5-123 : WPX3216: <ToggleControl> is missing required prop label:wordpress.hx.gutenberg.react.ReactNode." "${toggle_arguments[@]}"
expect_compile_failure toggle_wrong_checked "test-negative-static-block/toggle_wrong_checked/Main.hx:13: characters 28-31 : String should be Bool" "${toggle_arguments[@]}"
# Haxe would let null pass as Bool, and Genes would write
# Register.unsafeCast<boolean>(null); checked?: boolean takes undefined, not null.
expect_compile_failure toggle_null_checked "test-negative-static-block/toggle_null_checked/Main.hx:13: characters 28-32 : WPX3230: prop checked on <ToggleControl> takes Bool, not null; leave the prop out instead." "${toggle_arguments[@]}"
expect_compile_failure toggle_wrong_on_change "test-negative-static-block/toggle_wrong_on_change/Main.hx:12: characters 86-105 : error: Bool should be String" "${toggle_arguments[@]}"
expect_compile_failure toggle_unknown_prop "test-negative-static-block/toggle_unknown_prop/Main.hx:13: characters 19-28 : WPX3226: unknown prop isChecked on <ToggleControl>." "${toggle_arguments[@]}"

cp -f "${package_root}/build-tooling/package.json" "${tooling_root}/package.json"
cp -f "${package_root}/build-tooling/package-lock.json" "${tooling_root}/package-lock.json"
cp -f "${package_root}/scripts/run-static-block-playwright.mjs" "${tooling_root}/run-static-block-playwright.mjs"

if [[ "${docker_ready}" == "true" ]]; then
  docker run --rm \
    --user "$(id -u):$(id -g)" \
    --tmpfs /tmp:rw,exec,nosuid,nodev \
    -e npm_config_cache=/tmp/npm-cache \
    -v "${repository_root}:/repo:ro" \
    -v "${build_root}:/work" \
    -v "${replay_root}:/replay" \
    -v "${tooling_root}:/tooling" \
    -w /tooling \
    "${node_image}" \
    sh -eu -c '
      test "$(node --version)" = "v22.17.0"
      test "$(npm --version)" = "10.9.2"
      bash /repo/scripts/ci/fetch.sh npm ci --ignore-scripts --no-audit --no-fund
      for root in /work /replay; do
        ln -s /tooling/node_modules "${root}/node_modules"
        (
          cd "${root}"
          node /tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js \
            start editor.tsx --no-watch \
            --config /repo/packages/gutenberg/build-tooling/webpack.config.cjs \
            --output-path build/development
          node /tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js \
            build editor.tsx \
            --config /repo/packages/gutenberg/build-tooling/webpack.config.cjs \
            --output-path build/production
        )
      done
    '
else
  for output_root in "${build_root}" "${replay_root}"; do
    ln -s "${package_root}/build-tooling/node_modules" "${output_root}/node_modules"
    (
      export PATH="${local_node_bin}:${PATH}"
      cd "${output_root}"
      node node_modules/@wordpress/scripts/bin/wp-scripts.js \
        start editor.tsx --no-watch \
        --config "${package_root}/build-tooling/webpack.config.cjs" \
        --output-path build/development
      node node_modules/@wordpress/scripts/bin/wp-scripts.js \
        build editor.tsx \
        --config "${package_root}/build-tooling/webpack.config.cjs" \
        --output-path build/production
    )
  done
fi

stage_plugin() {
  local output_root="$1"
  local plugin_root="${output_root}/wordpress-plugin"
  mkdir -p "${plugin_root}"
  python3 "${package_root}/scripts/emit-static-block-assets.py" \
    --bundle-root "${output_root}/build/production" \
    --css "${package_root}/test/static-block-fixture/callout.css" \
    --output-root "${plugin_root}" \
    --manifest "${output_root}/assets.manifest.json"
  (
    cd "${repository_root}"
    "${lix_haxe}" \
      -cp packages/build/src \
      -cp packages/gutenberg/src \
      -cp packages/gutenberg/test/static-block-fixture/src \
      -main sdk061.fixture.MetadataMain \
      --macro 'wordpress.hx.gutenberg.block.Block.install()' \
      -D "wordpress_hx_block_profile=${profile_path}" \
      -D "wordpress_hx_block_assets=${output_root}/assets.manifest.json" \
      -D "wordpress_hx_block_output=${plugin_root}" \
      --interp
  )
}

stage_plugin "${build_root}"
stage_plugin "${replay_root}"

if [[ "${docker_ready}" == "true" ]]; then
  docker run --rm \
    --user "$(id -u):$(id -g)" \
    --tmpfs /tmp:rw,exec,nosuid,nodev \
    -v "${repository_root}:/repo:ro" \
    -v "${build_root}:/work" \
    -v "${replay_root}:/replay" \
    -v "${tooling_root}:/tooling" \
    -v "${evidence_root}:/evidence" \
    -w /tooling \
    "${node_image}" \
    sh -eu -c '
      test "$(node --version)" = "v22.17.0"
      for root in /work /replay; do
        node /repo/packages/gutenberg/scripts/verify-static-block-runtime.mjs \
          "${root}" \
          "${root}/wordpress-plugin/blocks/callout/block.json" \
          "${root}/static-block-plan.json" \
          "${root}/serialization-evidence.json"
      done
      node /repo/packages/gutenberg/scripts/verify-static-block.mjs \
        /repo/packages/gutenberg \
        /work /replay \
        /work/wordpress-plugin /replay/wordpress-plugin \
        /evidence/static-block-evidence.json
    '
else
  (
    export PATH="${local_node_bin}:${PATH}"
    cd "${package_root}/build-tooling"
    for output_root in "${build_root}" "${replay_root}"; do
      node "${package_root}/scripts/verify-static-block-runtime.mjs" \
        "${output_root}" \
        "${output_root}/wordpress-plugin/blocks/callout/block.json" \
        "${output_root}/static-block-plan.json" \
        "${output_root}/serialization-evidence.json"
    done
    node "${package_root}/scripts/verify-static-block.mjs" \
      "${package_root}" \
      "${build_root}" "${replay_root}" \
      "${build_root}/wordpress-plugin" "${replay_root}/wordpress-plugin" \
      "${evidence_root}/static-block-evidence.json"
  )
fi

if [[ "${skip_wordpress}" != "true" ]]; then
  "${package_root}/scripts/run-wordpress-static-block-lane.sh" \
    "${build_root}/wordpress-plugin" \
    "${tooling_root}" \
    "${evidence_root}"
fi

if [[ -n "${SDK061_EVIDENCE_OUTPUT:-}" ]]; then
  if [[ -e "${SDK061_EVIDENCE_OUTPUT}" ]]; then
    echo "SDK061_EVIDENCE_OUTPUT must not already exist" >&2
    exit 2
  fi
  mkdir -p "${SDK061_EVIDENCE_OUTPUT}"
  cp -f "${evidence_root}/static-block-evidence.json" "${SDK061_EVIDENCE_OUTPUT}/static-block-evidence.json"
  if [[ -f "${evidence_root}/wordpress-static-block.json" ]]; then
    cp -f "${evidence_root}/wordpress-static-block.json" "${SDK061_EVIDENCE_OUTPUT}/wordpress-static-block.json"
  fi
fi

echo "SDK-061 typed static block gate passed"
