#!/usr/bin/env bash
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository_root="$(git -C "${package_root}" rev-parse --show-toplevel)"
node_image="docker.io/library/node@sha256:b04ce4ae4e95b522112c2e5c52f781471a5cbc3b594527bcddedee9bc48c03a0"

for command_name in docker git haxe haxelib lix node npm python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "SDK-032 HXX gate requires ${command_name}" >&2
    exit 1
  fi
done

lix_package_path="$(npm root --global)/lix/package.json"
lix_haxe="$(npm prefix --global)/bin/haxe"
if [[ ! -f "${lix_package_path}" ]] \
  || [[ ! -x "${lix_haxe}" ]] \
  || [[ "$(node -p 'require(process.argv[1]).version' "${lix_package_path}")" != "15.12.4" ]] \
  || [[ "$(lix --version)" != "15.12.2" ]] \
  || [[ "$(basename "$(realpath "${lix_haxe}")")" != "haxeshim.js" ]]; then
  echo "SDK-032 HXX gate requires npm package Lix 15.12.4 (CLI reports 15.12.2)" >&2
  exit 1
fi
if [[ "$(cd "${package_root}" && "${lix_haxe}" --version)" != "4.3.7" ]]; then
  echo "SDK-032 HXX gate requires Lix-scoped Haxe 4.3.7" >&2
  exit 1
fi

python3 "${package_root}/scripts/verify-dependency-lock.py" --metadata-only
python3 "${package_root}/scripts/verify-hxx-profile.py"
(
  cd "${package_root}"
  bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download
)
# A changed catalog reaches every module that uses it on a warm compile server.
python3 "${package_root}/scripts/test-warm-hxx-profile.py"

(
  cd "${repository_root}"
  haxelib run formatter --check \
    -s "${package_root}/src" \
    -s "${package_root}/test/hxx-fixture/src" \
    -s "${package_root}/test/catalog-fixture/src" \
    -s "${package_root}/test/generic-children-fixture/src" \
    -s "${package_root}/test/null-props-fixture/src" \
    -s "${package_root}/test-negative-hxx" \
    -s "${repository_root}/packages/hxx/src"
)

weak_type_guard="${repository_root}/scripts/lint/haxe-weak-type-guard.py"
python3 "${weak_type_guard}" --self-test
python3 "${weak_type_guard}" \
  "${repository_root}/packages/hxx/src" \
  "${package_root}/src" \
  "${package_root}/test/hxx-fixture/src" \
  "${package_root}/test/catalog-fixture/src" \
  "${package_root}/test/generic-children-fixture/src" \
  "${package_root}/test/null-props-fixture/src" \
  "${package_root}/test-negative-hxx"

temporary_parent="${package_root}/.sdk032-tmp"
mkdir -p "${temporary_parent}"
build_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk032-build.XXXXXX")"
replay_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk032-replay.XXXXXX")"
tooling_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk032-tooling.XXXXXX")"

cleanup() {
	for temporary_root in "${tooling_root}" "${replay_root}" "${build_root}"; do
		case "${temporary_root}" in
			"${temporary_parent}"/wordpresshx-sdk032-*) rm -rf -- "${temporary_root}" || true ;;
      *) echo "refusing to remove unexpected temporary path: ${temporary_root}" >&2 ;;
    esac
  done
  rmdir "${temporary_parent}" 2>/dev/null || true
}
trap cleanup EXIT

generate_root() {
  local output_root="$1"
  (
    cd "${package_root}"
    "${lix_haxe}" profiles/hxx-strict.hxml -js "${output_root}/index.tsx"
  )
}

generate_root "${build_root}"
generate_root "${replay_root}"

# Arguments after the label and the diagnostic are passed to Haxe, such as a
# catalog selection.
expect_compile_failure() {
  local label="$1"
  local expected_diagnostic="$2"
  shift 2
  local output="${tooling_root}/negative-${label}.txt"
  if (
    cd "${package_root}"
    "${lix_haxe}" \
      profiles/hxx-common.hxml \
      "$@" \
      -cp "test-negative-hxx/${label}" \
      -main Main \
      -js "${tooling_root}/negative-${label}/index.tsx"
  ) >"${output}" 2>&1; then
    echo "negative HXX fixture unexpectedly compiled: ${label}" >&2
    exit 1
  fi
  if ! grep -F -- "${expected_diagnostic}" "${output}" >/dev/null \
    || ! grep -F -- "test-negative-hxx/${label}/Main.hx" "${output}" >/dev/null; then
    echo "negative HXX fixture failed for the wrong reason: ${label}" >&2
    sed -n '1,140p' "${output}" >&2
    exit 1
  fi
}

expect_compile_failure "missing_notice_children" "WPX3215"
expect_compile_failure "open_spread" "WPX3218"
expect_compile_failure "unknown_prop" "WPX3226"
expect_compile_failure "unsupported_switch" "WPX3213"
expect_compile_failure "invalid_button_type" "WPX3229"
expect_compile_failure "invalid_component_return" "WPX3209"
expect_compile_failure "wrong_event" "ReactMouseEvent<"
expect_compile_failure "wrong_ref" "String should be wordpress.hx.gutenberg.react.HtmlButtonElement"
# The condition of <if> has no type check of its own around it, so that Haxe's
# null safety follows a test in it; Haxe still reports it at the condition.
expect_compile_failure "if_condition" \
  "test-negative-hxx/if_condition/Main.hx:7: characters 20-25 : String should be Bool"
# A child that the component's children type rejects fails at the child, with
# the message of Genes's children check.
expect_compile_failure "wrong_child_type" \
  "test-negative-hxx/wrong_child_type/Main.hx:12: characters 25-49 : [GTS-HXX-CHILD-003] component \`Caption\` child expects \`String\` but received \`genes.react.Element\`."
# A children type that is a type parameter compiles: Genes binds it from the
# child. The lowerer used to reject it with WPX3225, because it could not name
# the type for a check that it then dropped.
(
  cd "${package_root}"
  "${lix_haxe}" \
    profiles/hxx-common.hxml \
    -cp test/generic-children-fixture/src \
    -main Main \
    -js "${tooling_root}/generic-children-fixture/index.tsx"
)

# Haxe on JavaScript lets null pass as Bool, String or an enum abstract, and
# Genes would hide it from TypeScript behind Register.unsafeCast. The lowerer
# rejects a null literal, also in a branch of a conditional or a switch, at
# the literal, for a prop whose TypeScript type does not take null: an
# optional prop of a catalog component or an HTML element (prop?: T), any
# prop of a function component whose props type @:ts.type names, an
# @:ts.optional field, and a required prop that is not Null<T>. These views
# are not kept, so the error comes from typing, not from Genes's check of
# generated code.
expect_compile_failure "null_bool_prop" \
  "test-negative-hxx/null_bool_prop/Main.hx:8: characters 28-32 : WPX3230: prop disabled on <Button> takes Bool, not null; leave the prop out instead."
expect_compile_failure "null_enum_prop" \
  "test-negative-hxx/null_enum_prop/Main.hx:8: characters 27-31 : WPX3230: prop variant on <Button> takes wordpress.hx.gutenberg.components.ButtonVariant, not null; leave the prop out instead."
expect_compile_failure "null_ternary_prop" \
  "test-negative-hxx/null_ternary_prop/Main.hx:8: characters 42-46 : WPX3230: prop disabled on <Button> takes Bool, not null; leave the prop out instead."
expect_compile_failure "null_fallback_prop" \
  "test-negative-hxx/null_fallback_prop/Main.hx:8: characters 53-57 : WPX3230: prop disabled on <Button> takes Bool, not null; leave the prop out instead."
expect_compile_failure "null_required_prop" \
  "test-negative-hxx/null_required_prop/Main.hx:7: characters 30-34 : WPX3230: prop text on <Main.Caption> takes String, not null."
expect_compile_failure "null_html_prop" \
  "test-negative-hxx/null_html_prop/Main.hx:7: characters 28-32 : WPX3230: prop disabled on <button> takes Bool, not null; leave the prop out instead."
expect_compile_failure "null_wrapped_props" \
  "test-negative-hxx/null_wrapped_props/Main.hx:13: characters 37-41 : WPX3230: prop disabled on <Main.SaveButton> takes Bool, not null; leave the prop out instead."
expect_compile_failure "null_ts_optional_prop" \
  "test-negative-hxx/null_ts_optional_prop/Main.hx:8: characters 30-34 : WPX3230: prop note on <Main.Caption> takes String, not null; leave the prop out instead."
expect_compile_failure "null_switch_prop" \
  "test-negative-hxx/null_switch_prop/Main.hx:11: characters 25-29 : WPX3230: prop disabled on <Button> takes Bool, not null; leave the prop out instead."
# Even a null-safe view can spread an object with a nullable field. A direct
# object literal keeps the value in scope for Haxe's own flow-sensitive check.
expect_compile_failure "null_spread_value" \
  "test-negative-hxx/null_spread_value/Main.hx:11: characters 29-36 : WPX3230: spread prop checked on <ToggleControl> can be null. Supply a non-null value." \
  -D wordpress_hx_browser_hxx_catalog=editor-plugin
expect_compile_failure "null_spread_optional" \
  "test-negative-hxx/null_spread_optional/Main.hx:10: characters 29-36 : WPX3230: spread prop checked on <ToggleControl> can be null. Supply a non-null value." \
  -D wordpress_hx_browser_hxx_catalog=editor-plugin
expect_compile_failure "null_spread_inline" \
  "test-negative-hxx/null_spread_inline/Main.hx:10: characters 39-44 : Null safety: Cannot cast nullable value to not nullable type." \
  -D wordpress_hx_browser_hxx_catalog=editor-plugin

expect_compile_failure "null_spread_provider" \
  "test-negative-hxx/null_spread_provider/Main.hx:11: characters 23-28 : WPX3230: spread on <Button> has a nullable props type. Check for null, then assign the object to a local of type wordpress.hx.gutenberg.components.ButtonProps and spread that local."
expect_compile_failure "null_spread_mapped" \
  "test-negative-hxx/null_spread_mapped/Main.hx:11: characters 43-48 : Null safety: Cannot cast nullable value to not nullable type."

expect_compile_failure "null_spread_conditional" \
  "test-negative-hxx/null_spread_conditional/Main.hx:11: characters 52-57 : Null safety: Cannot cast nullable value to not nullable type."

expect_compile_failure "null_spread_fallback" \
  "test-negative-hxx/null_spread_fallback/Main.hx:11: characters 54-59 : Null safety: Cannot cast nullable value to not nullable type."
expect_compile_failure "null_spread_handler" \
  "test-negative-hxx/null_spread_handler/Main.hx:11: characters 81-86 : Null safety: Cannot cast nullable value to not nullable type."

# Props whose TypeScript type takes null keep taking it: an optional prop of a
# Haxe function component whose props type Genes writes, a required Null<T>
# prop, a ReactNode prop, key and ref.
(
  cd "${package_root}"
  "${lix_haxe}" \
    profiles/hxx-common.hxml \
    -cp test/null-props-fixture/src \
    -main Main \
    -js "${tooling_root}/null-props-fixture/index.tsx"
)

# Catalogs compose: a compile may select several, and two catalogs may admit
# the same component only with identical entries. wphx's editor compile
# selects every catalog of the profile, read from the profile directory in
# name order, as the fixture does.
all_catalogs="$(
  cd "${package_root}/src/wordpress/hx/gutenberg/profile"
  for catalog in wp70-release.*.browser-hxx.json; do
    catalog="${catalog#wp70-release.}"
    printf '%s\n' "${catalog%.browser-hxx.json}"
  done | LC_ALL=C sort | paste -sd, -
)"
(
  cd "${package_root}"
  "${lix_haxe}" \
    profiles/hxx-common.hxml \
    -D "wordpress_hx_browser_hxx_catalog=${all_catalogs}" \
    -cp test/catalog-fixture/src \
    -main Main \
    -js "${tooling_root}/catalog-fixture/index.tsx"
)
expect_compile_failure "malformed_profile" \
  "test-negative-hxx/malformed_profile/Main.hx:7: characters 10-45 : WPX3202: browser HXX profile data for wp70-release is malformed: root is missing field policy."
expect_compile_failure "malformed_catalog" \
  "test-negative-hxx/malformed_catalog/Main.hx:7: characters 10-48 : WPX3202: browser HXX catalog incomplete for wp70-release is malformed: components[0] is missing field request." \
  -D wordpress_hx_browser_hxx_catalog=incomplete
expect_compile_failure "conflicting_catalog" \
  "WPX3202: browser HXX component PanelBody differs between catalog editor-plugin and catalog conflict-fixture." \
  -D wordpress_hx_browser_hxx_catalog=editor-plugin,conflict-fixture
expect_compile_failure "unknown_catalog" "WPX3201: no browser HXX catalog missing-fixture exists for wp70-release." \
  -D wordpress_hx_browser_hxx_catalog=editor-plugin,missing-fixture
expect_compile_failure "unknown_catalog" "WPX3202: browser HXX catalog editor-plugin is selected twice." \
  -D wordpress_hx_browser_hxx_catalog=editor-plugin,editor-plugin

cp -f "${package_root}/hxx-tooling/package.json" "${tooling_root}/package.json"
cp -f "${package_root}/hxx-tooling/package-lock.json" "${tooling_root}/package-lock.json"
cp -f "${package_root}/scripts/verify-hxx.mjs" "${tooling_root}/verify-hxx.mjs"
cp -f "${package_root}/test/hxx-runtime/runtime-entry.tsx" "${tooling_root}/runtime-entry.tsx"
cp -f "${package_root}/test/hxx-runtime/visual-entry.tsx" "${tooling_root}/visual-entry.tsx"

container_build_root="/repo/packages/gutenberg/.sdk032-tmp/$(basename "${build_root}")"
container_replay_root="/repo/packages/gutenberg/.sdk032-tmp/$(basename "${replay_root}")"
docker run --rm \
  --user "$(id -u):$(id -g)" \
  -e npm_config_cache=/tmp/npm-cache \
  -v "${repository_root}:/repo:ro" \
  -v "${build_root}:${container_build_root}" \
  -v "${replay_root}:${container_replay_root}" \
  -v "${tooling_root}:/tooling" \
  -w /tooling \
  "${node_image}" \
  sh -eu -c '
    test "$(node --version)" = "v22.17.0"
    test "$(npm --version)" = "10.9.2"
    bash /repo/scripts/ci/fetch.sh npm ci --ignore-scripts --no-audit --no-fund
    node ./verify-hxx.mjs /repo/packages/gutenberg "$1" "$2"
  ' _ "${container_build_root}" "${container_replay_root}"

if [[ -n "${SDK032_VISUAL_OUTPUT:-}" ]]; then
  mkdir -p -- "${SDK032_VISUAL_OUTPUT}"
  visual_output="$(cd "${SDK032_VISUAL_OUTPUT}" && pwd -P)"
  case "${visual_output}" in
    /|"${repository_root}"|"${package_root}")
      echo "refusing unsafe SDK032_VISUAL_OUTPUT: ${visual_output}" >&2
      exit 1
      ;;
  esac
  cp -f "${package_root}/test/hxx-runtime/index.html" "${visual_output}/index.html"
  cp -f "${build_root}/runtime/visual/proof.js" "${visual_output}/proof.js"
  cp -f "${build_root}/runtime/visual/proof.js.map" "${visual_output}/proof.js.map"
  cp -f "${build_root}/runtime/visual/proof.css" "${visual_output}/proof.css"
  cp -f "${build_root}/runtime/visual/proof.css.map" "${visual_output}/proof.css.map"
  echo "SDK-032 visual fixture written to ${visual_output}"
fi

echo "SDK-032 typed React/Gutenberg HXX gate passed"
