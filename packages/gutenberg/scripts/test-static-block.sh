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
  -s "${package_root}/test/save-effects-fixture/src" \
  -s "${package_root}/test/comment-attributes-fixture/src" \
  -s "${package_root}/test/enum-attributes-fixture/src" \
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
  "${package_root}/test/save-effects-fixture/src" \
  "${package_root}/test/comment-attributes-fixture/src" \
  "${package_root}/test/enum-attributes-fixture/src" \
  "${package_root}/test-negative-static-block"

temporary_parent="${package_root}/.sdk061-tmp"
mkdir -p "${temporary_parent}"
build_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-build.XXXXXX")"
replay_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-replay.XXXXXX")"
tooling_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-tooling.XXXXXX")"
evidence_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-evidence.XXXXXX")"
negative_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk061-negative.XXXXXX")"

cleanup() {
  wait
  for temporary_root in "${negative_root}" "${evidence_root}" "${tooling_root}" "${replay_root}" "${build_root}"; do
    case "${temporary_root}" in
      "${temporary_parent}"/wordpresshx-sdk061-*) rm -rf -- "${temporary_root}" || true ;;
      *) echo "refusing unexpected SDK-061 temporary path: ${temporary_root}" >&2 ;;
    esac
  done
  rmdir "${temporary_parent}" 2>/dev/null || true
}
trap cleanup EXIT

# Runs a check in the background, one for each processor at a time. Every check
# writes only files of its own, so their order does not matter.
job_limit="$(getconf _NPROCESSORS_ONLN)"
background_jobs=()
next_job=0
failed_jobs=0
wait_for_next_job() {
  wait "${background_jobs[next_job]}" || failed_jobs=$((failed_jobs + 1))
  next_job=$((next_job + 1))
}
in_background() {
  if (( ${#background_jobs[@]} - next_job >= job_limit )); then
    wait_for_next_job
  fi
  "$@" &
  background_jobs+=("$!")
}
# Each failed check has already said why.
wait_for_checks() {
  while (( next_job < ${#background_jobs[@]} )); do
    wait_for_next_job
  done
  if (( failed_jobs > 0 )); then
    echo "${failed_jobs} static block checks failed" >&2
    exit 1
  fi
}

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
  # A save view written in ordinary typed Haxe (components, helpers, an
  # abstract, an enum, a class with a getter and toString, an iterator,
  # using, a regular expression), which the effect check (WPX6122) admits.
  # verify-static-block-runtime.mjs serializes it with WordPress and
  # compares the bytes with test/expected/save-effects.json.
  mkdir -p "${output_root}/save-effects"
  (
    cd "${package_root}"
    "${lix_haxe}" profiles/hxx-common.hxml \
      -cp ../build/src \
      -D wordpress_hx_browser_hxx_catalog=static-block \
      -cp test/save-effects-fixture/src \
      -main recipes.Main \
      -D "wordpress_hx_static_block_plan=${output_root}/save-effects/static-block-plan.json" \
      -js "${output_root}/save-effects/editor.tsx"
  )
  # Every kind of read that a deprecation's isEligible can make from the
  # block comment (CommentAttributes): verify-static-block-runtime.mjs calls
  # it with the comments of test/expected/comment-attributes.json.
  mkdir -p "${output_root}/comment-reads"
  (
    cd "${package_root}"
    "${lix_haxe}" profiles/hxx-common.hxml \
      -cp ../build/src \
      -D wordpress_hx_browser_hxx_catalog=static-block \
      -cp test/comment-attributes-fixture/src \
      -main comments.Reads \
      -D "wordpress_hx_static_block_plan=${output_root}/comment-reads/static-block-plan.json" \
      -js "${output_root}/comment-reads/editor.tsx"
  )
  # Blocks with enum attributes: every function that WordPress calls with
  # them, and every place that writes them. verify-static-block-runtime.mjs
  # runs this registration on WordPress's packages, against
  # test/expected/enum-attributes.json, and the WordPress lane loads it.
  mkdir -p "${output_root}/enum-attributes"
  (
    cd "${package_root}"
    "${lix_haxe}" profiles/hxx-common.hxml \
      -cp ../build/src \
      -D wordpress_hx_browser_hxx_catalog=static-block \
      -cp test/enum-attributes-fixture/src \
      -main panels.Main \
      -D "wordpress_hx_static_block_plan=${output_root}/enum-attributes/static-block-plan.json" \
      -D "wordpress_hx_static_block_output=${output_root}/enum-attributes" \
      -js "${output_root}/enum-attributes/editor.tsx"
  )
}

in_background generate_browser "${build_root}"
in_background generate_browser "${replay_root}"

# usage: expect_compile_failure <fixture> <diagnostic> [extra Haxe arguments...]
# The error must name a file of the fixture: Main.hx, or the helper it calls.
# The compiles run in the background; wait_for_checks reports the failed ones.
refused_fixtures=0
expect_compile_failure() {
  refused_fixtures=$((refused_fixtures + 1))
  in_background check_compile_failure "$@"
}
check_compile_failure() {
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
      -js "${negative_root}/${fixture}/editor.tsx"
  ) >"${output}" 2>&1; then
    echo "negative static block fixture unexpectedly compiled: ${fixture}" >&2
    exit 1
  fi
  if ! grep -F -- "${diagnostic}" "${output}" >/dev/null \
    || ! grep -F -- "test-negative-static-block/${fixture}/" "${output}" >/dev/null; then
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
expect_compile_failure deprecated_api "test-negative-static-block/deprecated_api/Main.hx:18: characters 18-19 : WPX6114: deprecation apiVersion must be the integer literal 3. Omit it for legacy wrapper classes."
expect_compile_failure missing_title WPX6110
expect_compile_failure string_category WPX6027
expect_compile_failure leading_digit_name WPX6111

# Current and deprecated schemas must use the same keys as their generated reads.
expect_compile_failure save_effect_numeric_native 'test-negative-static-block/save_effect_numeric_native/Main.hx:10: characters 2-10 : WPX6011: WordPress stores attribute `minutes`, but JavaScript reads `notRegistered`. Fix: Remove @:native from this field.'
# A later matching @:native cannot undo the first rename in the legacy schema.
expect_compile_failure renamed_legacy_attribute 'test-negative-static-block/renamed_legacy_attribute/Main.hx:9: characters 2-10 : WPX6011: WordPress stores attribute `text`, but JavaScript reads `message`. Fix: Remove @:native from this field.'

# A save view, current or deprecated, may only read its props and build
# markup (WPX6122). Each fixture writes, reads or calls something else, and
# the error names the expression that does it, in whichever file it is,
# with the calls that lead there: writes to a static, to a variable of the
# code around a function literal, and to an attribute's array; reads of a
# mutable static, of a static final whose type lets it change, of a
# variable around a function literal, and of a static final whose
# initializer reads the clock; Math.random, Date, js.Browser, js.Syntax,
# trace, a React hook, BlockProps.edit, an @:native extern, an editor
# component, a dynamic function, an interface call, a function held in a
# value or a static, and a save that is not a static function or literal.
# Calls that do not look like calls are followed: a helper and a component,
# a get_ and a set_ accessor, the toString that joining to a string runs,
# Std.string of a structure, an @:op operator, @:from and @:to conversions,
# a using extension, an inline function and a macro (checked after
# expansion), and the next() of a for loop.
expect_compile_failure save_effect_attribute_sort "test-negative-static-block/save_effect_attribute_sort/Main.hx:15: characters 3-73 : WPX6122: The save view \`Main.save\` calls \`Array.sort\` on an array that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure save_effect_block_props_edit "test-negative-static-block/save_effect_block_props_edit/Main.hx:11: characters 17-56 : WPX6122: The save view \`Main.save\` calls \`BlockProps.edit\`, a hook of the edit view. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Use \`BlockProps.save\` or \`InnerBlocksProps.save\` in a save view."
expect_compile_failure save_effect_browser "test-negative-static-block/save_effect_browser/Main.hx:10: characters 3-20 : WPX6122: The save view \`Main.save\` runs JavaScript that the compiler cannot see, such as \`js.Browser\` or \`js.Syntax\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Do it in the edit view, and keep the result in a block attribute."
expect_compile_failure save_effect_callback_prop "test-negative-static-block/save_effect_callback_prop/Main.hx:14: characters 14-40 : WPX6122: The save view \`Main.save\` renders \`<Line>\`, which uses the function \`decorate\` of a value that it did not make, so the compiler cannot tell which code runs. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Call a named function instead."
expect_compile_failure save_effect_captured_read "test-negative-static-block/save_effect_captured_read/Main.hx:17: characters 64-69 : WPX6122: The save view of \`wordpresshx/save-effect-captured-read\` reads the variable \`theme\`, which code outside the function can change. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Write the save view as a static function, and read the value from \`props.attributes\`."
expect_compile_failure save_effect_captured_write "test-negative-static-block/save_effect_captured_write/Main.hx:17: characters 5-12 : WPX6122: The save view of \`wordpresshx/save-effect-captured-write\` writes the variable \`count\`, which lives outside the function. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Declare the variable inside the function."
expect_compile_failure save_effect_clock "test-negative-static-block/save_effect_clock/Main.hx:10: characters 16-26 : WPX6122: The save view \`Main.save\` reads the clock or the time zone (\`Date\`). WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Store the date in a block attribute from the edit view."
expect_compile_failure save_effect_component "test-negative-static-block/save_effect_component/Main.hx:12: characters 3-11 : WPX6122: The save view \`Main.save\` renders \`<Badge>\`, which writes the static field \`Main.badges\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_deprecated_save "test-negative-static-block/save_effect_deprecated_save/Main.hx:13: characters 3-16 : WPX6122: The save view \`Main.legacySave\` of deprecation 0.9.0 writes the static field \`Main.legacySaves\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_dynamic_function "test-negative-static-block/save_effect_dynamic_function/Main.hx:14: characters 14-46 : WPX6122: The save view \`Main.save\` calls \`Main.format\`, a \`dynamic\` function that other code can replace. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Remove \`dynamic\` from the function."
expect_compile_failure save_effect_editor_component "test-negative-static-block/save_effect_editor_component/Main.hx:13: characters 16-25 : WPX6122: The save view \`Main.save\` renders the editor component \`<PlainText>\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Use HTML elements and your own components in a save view."
expect_compile_failure save_effect_either_argument "test-negative-static-block/save_effect_either_argument/Main.hx:15: characters 22-31 : WPX6122: The save view \`Main.save\` uses an \`EitherType\` that can hide an object behind a different type. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Use a concrete type or handle each case of an enum with a \`switch\`."
expect_compile_failure save_effect_from_conversion "test-negative-static-block/save_effect_from_conversion/Tone.hx:7: characters 19-32 : WPX6122: The save view \`Main.save\` calls \`Tone.fromText\`, which calls \`Math.random\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Choose the value in the edit view and keep it in a block attribute."
expect_compile_failure save_effect_function_static "test-negative-static-block/save_effect_function_static/Main.hx:17: characters 30-34 : WPX6122: The save view \`Main.save\` calls the function that the static field \`Main.next\` holds, which may keep state between saves. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Call a static function by name."
expect_compile_failure save_effect_getter "test-negative-static-block/save_effect_getter/Palette.hx:7: characters 3-10 : WPX6122: The save view \`Main.save\` calls \`Palette.get_current\`, which writes the static field \`Palette.reads\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_helper "test-negative-static-block/save_effect_helper/Format.hx:9: characters 17-21 : WPX6122: The save view \`Main.save\` calls \`Format.label\`, which calls \`Format.count\`, which reads \`Format.seen\`, whose type \`haxe.ds.Map<String, Int>\` lets other code change it. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Give it a type that cannot change, such as \`haxe.ds.ReadOnlyArray<String>\` for an array."
expect_compile_failure save_effect_hook "test-negative-static-block/save_effect_hook/Main.hx:11: characters 17-51 : WPX6122: The save view \`Main.save\` calls the React hook \`useState\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Call hooks in the edit view; a save view only reads \`props.attributes\`."
expect_compile_failure save_effect_inline "test-negative-static-block/save_effect_inline/Main.hx:17: characters 14-44 : WPX6122: The save view \`Main.save\` writes the static field \`Main.inlined\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_interface "test-negative-static-block/save_effect_interface/Main.hx:10: characters 10-29 : WPX6122: The save view \`Main.save\` calls \`Main.labeled\`, which calls \`Labeler.label\` through an interface, so the compiler cannot tell which method runs. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Call the method on a class type."
# For a string array the diagnostic belongs on the authored call and gives a concrete replacement.
expect_compile_failure save_effect_lambda_has 'test-negative-static-block/save_effect_lambda_has/Main.hx:15: characters 17-59 : WPX6122: The save view `Main.save` calls `Lambda.has`, whose iterator the compiler cannot verify. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Use `values.contains(text)` for an exact match in an `Array<String>`.'
expect_compile_failure migrate_effect_lambda_has 'test-negative-static-block/migrate_effect_lambda_has/Main.hx:18: characters 17-46 : WPX6123: The migration `Main.migrate` of deprecation 0.9.0 calls `Lambda.has`, whose iterator the compiler cannot verify. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Use `values.contains(text)` for an exact match in an `Array<String>`.'
# Switching to Array.contains would still leave the search value nondeterministic.
expect_compile_failure save_effect_lambda_has_argument 'test-negative-static-block/save_effect_lambda_has_argument/Main.hx:15: characters 51-64 : WPX6122: The save view `Main.save` calls `Math.random`.'
expect_compile_failure save_effect_map_callback 'test-negative-static-block/save_effect_map_callback/Main.hx:15: characters 59-72 : WPX6122: The save view `Main.save` calls `Math.random`.'
expect_compile_failure migrate_effect_map_write 'test-negative-static-block/migrate_effect_map_write/Main.hx:19: characters 4-21 : WPX6123: The migration `Main.migrate` of deprecation 0.9.0 writes an element of an array that it did not make.'
expect_compile_failure save_effect_map_reassigned 'test-negative-static-block/save_effect_map_reassigned/Main.hx:19: characters 18-62 : WPX6122: The save view `Main.save` uses the function `iterator` of a value that it did not make, so the compiler cannot tell which code runs.'
expect_compile_failure save_effect_membership_alias 'test-negative-static-block/save_effect_membership_alias/Main.hx:16: characters 3-24 : WPX6122: The save view `Main.save` calls `haxe.IMap.set` through an interface'
expect_compile_failure save_effect_membership_capture 'test-negative-static-block/save_effect_membership_capture/Main.hx:16: characters 36-52 : WPX6122: The save view `Main.save` calls `haxe.IMap.exists` through an interface'
expect_compile_failure save_effect_membership_shadow 'test-negative-static-block/save_effect_membership_shadow/Main.hx:16: characters 3-24 : WPX6122: The save view `Main.save` calls `haxe.IMap.set` through an interface'
expect_compile_failure migrate_effect_membership_argument 'test-negative-static-block/migrate_effect_membership_argument/Main.hx:20: characters 18-31 : WPX6123: The migration `Main.migrate` of deprecation 0.9.0 calls `Math.random`.'
expect_compile_failure save_effect_iterator "test-negative-static-block/save_effect_iterator/Ticks.hx:16: characters 10-18 : WPX6122: The save view \`Main.save\` calls \`Ticks.next\`, which writes the static field \`Ticks.issued\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_js_code "test-negative-static-block/save_effect_js_code/Main.hx:10: characters 21-56 : WPX6122: The save view \`Main.save\` runs JavaScript that the compiler cannot see, such as \`js.Browser\` or \`js.Syntax\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Do it in the edit view, and keep the result in a block attribute."
expect_compile_failure save_effect_literal_argument "test-negative-static-block/save_effect_literal_argument/Main.hx:10: characters 62-75 : WPX6122: The save view \`Main.save\` calls \`Math.random\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Choose the value in the edit view and keep it in a block attribute."
expect_compile_failure save_effect_literal_attribute "test-negative-static-block/save_effect_literal_attribute/Main.hx:15: characters 30-48 : WPX6122: The save view \`Main.save\` calls \`Array.push\` on an array that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure save_effect_local_argument "test-negative-static-block/save_effect_local_argument/Main.hx:11: characters 22-35 : WPX6122: The save view \`Main.save\` calls \`Math.random\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Choose the value in the edit view and keep it in a block attribute."
expect_compile_failure save_effect_local_capture "test-negative-static-block/save_effect_local_capture/Main.hx:10: characters 44-62 : WPX6122: The save view \`Main.save\` calls \`Array.push\` on an array that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure save_effect_local_mixed "test-negative-static-block/save_effect_local_mixed/Main.hx:15: characters 44-62 : WPX6122: The save view \`Main.save\` calls \`Array.push\` on an array that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure save_effect_local_retained "test-negative-static-block/save_effect_local_retained/Main.hx:11: characters 18-26 : WPX6122: The save view \`Main.save\` reads the static variable \`previous\`, which other code can change. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Make it a \`static final\` of a type that cannot change, or a block attribute."
expect_compile_failure save_effect_local_static "test-negative-static-block/save_effect_local_static/Main.hx:10: characters 44-62 : WPX6122: The save view \`Main.save\` calls \`Array.push\` on an array that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure save_effect_macro "test-negative-static-block/save_effect_macro/Stamped.hx:5: characters 31-41 : WPX6122: The save view \`Main.save\` reads the clock or the time zone (\`Date\`). WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Store the date in a block attribute from the edit view."
expect_compile_failure save_effect_mutable_static "test-negative-static-block/save_effect_mutable_static/Main.hx:12: characters 24-29 : WPX6122: The save view \`Main.save\` reads the static variable \`Main.theme\`, which other code can change. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Make it a \`static final\` of a type that cannot change, or a block attribute."
expect_compile_failure save_effect_mutable_static_final "test-negative-static-block/save_effect_mutable_static_final/Main.hx:12: characters 24-29 : WPX6122: The save view \`Main.save\` reads \`Main.TONES\`, whose type \`Array<String>\` lets other code change it. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Give it a type that cannot change, such as \`haxe.ds.ReadOnlyArray<String>\` for an array."
expect_compile_failure save_effect_native_extern "test-negative-static-block/save_effect_native_extern/Main.hx:15: characters 3-52 : WPX6122: The save view \`Main.save\` calls \`Storage.setItem\`, whose code the compiler cannot see. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Call it in the edit view and keep the result in a block attribute."
expect_compile_failure save_effect_not_function "test-negative-static-block/save_effect_not_function/Main.hx:20: characters 10-20 : WPX6122: The save view of \`wordpresshx/save-effect-not-function\` is not a static function or a function written in place, so the compiler cannot see the code that runs. Fix: Pass a static function by name, as \`save: Views.save\`."
# The Int token is special only in the standard test of a proved numeric value.
expect_compile_failure save_effect_int_private 'test-negative-static-block/save_effect_int_private/Main.hx:17: characters 27-50 : WPX6122: The save view `Main.save` tests a number whose conversion could run user code.'
expect_compile_failure save_effect_int_token 'test-negative-static-block/save_effect_int_token/Main.hx:17: characters 53-57 : WPX6122: The save view `Main.save` uses the class `Main` as a value'
expect_compile_failure save_effect_int_shadow 'test-negative-static-block/save_effect_int_shadow/Main.hx:17: characters 53-56 : WPX6122: The save view `Main.save` uses the class `Int` as a value'
expect_compile_failure migrate_effect_int_argument 'test-negative-static-block/migrate_effect_int_argument/Main.hx:9: characters 50-63 : WPX6123: The migration `Main.migrate` of deprecation 0.9.0 calls `Math.random`.'
expect_compile_failure save_effect_numeric_private "test-negative-static-block/save_effect_numeric_private/Main.hx:17: characters 28-51 : WPX6122: The save view \`Main.save\` tests a number whose conversion could run user code. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Read a numeric attribute directly from the callback input, or use arithmetic on those numbers and literals."
expect_compile_failure save_effect_operator "test-negative-static-block/save_effect_operator/Score.hx:5: characters 3-14 : WPX6122: The save view \`Main.save\` calls \`Score.add\`, which writes the static field \`Score.additions\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_random "test-negative-static-block/save_effect_random/Main.hx:10: characters 45-58 : WPX6122: The save view \`Main.save\` calls \`Math.random\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Choose the value in the edit view and keep it in a block attribute."
expect_compile_failure save_effect_record_alias "test-negative-static-block/save_effect_record_alias/Main.hx:20: characters 3-24 : WPX6122: The save view \`Main.save\` writes the field \`label\` of an object that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Build a new object with the fields you need. An array copy still shares the original objects."
expect_compile_failure save_effect_record_escape "test-negative-static-block/save_effect_record_escape/Main.hx:18: characters 3-53 : WPX6122: The save view \`Main.save\` writes the field \`label\` of an object that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Build a new object with the fields you need. An array copy still shares the original objects."
expect_compile_failure save_effect_record_index "test-negative-static-block/save_effect_record_index/Main.hx:18: characters 16-29 : WPX6122: The save view \`Main.save\` calls \`Math.random\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Choose the value in the edit view and keep it in a block attribute."
expect_compile_failure save_effect_record_mixed "test-negative-static-block/save_effect_record_mixed/Main.hx:19: characters 3-24 : WPX6122: The save view \`Main.save\` writes the field \`label\` of an object that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Build a new object with the fields you need. An array copy still shares the original objects."
expect_compile_failure save_effect_record_replaced "test-negative-static-block/save_effect_record_replaced/Main.hx:19: characters 3-24 : WPX6122: The save view \`Main.save\` writes the field \`label\` of an object that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Build a new object with the fields you need. An array copy still shares the original objects."
expect_compile_failure save_effect_record_shallow "test-negative-static-block/save_effect_record_shallow/Main.hx:18: characters 3-24 : WPX6122: The save view \`Main.save\` writes the field \`label\` of an object that it did not make. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Build a new object with the fields you need. An array copy still shares the original objects."
expect_compile_failure save_effect_setter "test-negative-static-block/save_effect_setter/Box.hx:9: characters 3-11 : WPX6122: The save view \`Main.save\` calls \`Box.set_text\`, which writes the static field \`Box.writes\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_static_initializer "test-negative-static-block/save_effect_static_initializer/Main.hx:9: characters 29-39 : WPX6122: The save view \`Main.save\` reads \`Main.STAMP\`, whose initializer reads the clock or the time zone (\`Date\`). WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Store the date in a block attribute from the edit view."
expect_compile_failure save_effect_static_write "test-negative-static-block/save_effect_static_write/Main.hx:12: characters 3-10 : WPX6122: The save view \`Main.save\` writes the static field \`Main.saves\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_enum_text "test-negative-static-block/save_effect_enum_text/Main.hx:28: characters 52-73 : WPX6122: The save view \`Main.save\` turns a \`Tone\` into text, which runs code the compiler cannot follow. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Write a \`switch\` that gives the text of each constructor."
expect_compile_failure save_effect_std_string "test-negative-static-block/save_effect_std_string/Main.hx:11: characters 25-29 : WPX6122: The save view \`Main.save\` turns a \`{ message : String, label : String }\` into text, which runs code the compiler cannot follow. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Build the text from its fields."
expect_compile_failure save_effect_to_conversion "test-negative-static-block/save_effect_to_conversion/Level.hx:5: characters 10-15 : WPX6122: The save view \`Main.save\` calls \`Level.toText\`, which reads the static variable \`Level.names\`, which other code can change. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Make it a \`static final\` of a type that cannot change, or a block attribute."
expect_compile_failure save_effect_to_string "test-negative-static-block/save_effect_to_string/Stamp.hx:7: characters 3-12 : WPX6122: The save view \`Main.save\` calls \`Stamp.toString\`, which writes the static field \`Stamp.printed\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_trace "test-negative-static-block/save_effect_trace/Main.hx:10: characters 3-8 : WPX6122: The save view \`Main.save\` calls \`trace\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Remove the \`trace\` call."
expect_compile_failure save_effect_using "test-negative-static-block/save_effect_using/Shout.hx:5: characters 3-11 : WPX6122: The save view \`Main.save\` calls \`Shout.shout\`, which writes the static field \`Shout.shouts\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
# Found by the independent review: field initializers, which Haxe moves
# into the constructor after typing; a class instance seen through a
# structure; a component held in a static field; an extern save view; a loop
# over a type parameter; Array.join, which turns each element into text; a
# static final whose class has a subclass with state; and registering
# without StaticBlock.register, which is private to the builder.
expect_compile_failure save_effect_field_initializer "test-negative-static-block/save_effect_field_initializer/Numbered.hx:5: characters 24-32 : WPX6122: The save view \`Main.save\` makes a \`Numbered\`, whose field \`id\` starts with code that writes the static field \`Numbered.issued\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_structure_of_class "test-negative-static-block/save_effect_structure_of_class/Leaky.hx:7: characters 3-10 : WPX6122: The save view \`Main.save\` calls \`Leaky.label\`, which writes the static field \`Leaky.calls\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_tag_static_function "test-negative-static-block/save_effect_tag_static_function/Main.hx:21: characters 14-21 : WPX6122: The save view \`Main.save\` calls the function that the static field \`Main.Counted\` holds, which may keep state between saves. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Call a static function by name."
expect_compile_failure save_effect_extern_index "test-negative-static-block/save_effect_extern_index/Main.hx:17: characters 34-58 : WPX6122: The save view \`Main.save\` uses the field \`_hx_index\` of a value whose type the compiler does not know. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Give the value a type."
expect_compile_failure save_effect_extern_root "test-negative-static-block/save_effect_extern_root/Main.hx:15: characters 10-20 : WPX6122: The save view \`Views.save\` is an extern function, whose code the compiler cannot see. Fix: Write the save view as a Haxe function."
expect_compile_failure save_effect_type_parameter_loop "test-negative-static-block/save_effect_type_parameter_loop/Main.hx:11: characters 16-21 : WPX6122: The save view \`Main.save\` calls \`Main.sum\`, which loops over \`sum.T\`, whose \`next\` the compiler cannot see. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Loop over an \`Array\`."
expect_compile_failure save_effect_join_to_string "test-negative-static-block/save_effect_join_to_string/Stamp.hx:7: characters 3-12 : WPX6122: The save view \`Main.save\` calls \`Stamp.toString\`, which writes the static field \`Stamp.printed\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_subclass_state "test-negative-static-block/save_effect_subclass_state/Main.hx:12: characters 24-28 : WPX6122: The save view \`Main.save\` reads \`Main.TONE\`, whose type \`Tone\` lets other code change it. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Give it a type that cannot change, such as \`haxe.ds.ReadOnlyArray<String>\` for an array."
expect_compile_failure save_effect_direct_register "test-negative-static-block/save_effect_direct_register/Main.hx:15: characters 61-69 : Cannot access private field register"
# A translation in a helper: reported when the compile generates its output,
# after the project API's own check of a save view's body (WPHX7864).
expect_compile_failure save_effect_translation_helper "test-negative-static-block/save_effect_translation_helper/Main.hx:12: characters 10-41 : WPX6122: The save view \`Main.save\` calls \`Main.heading\`, which translates its text. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Make the text the default of a block attribute, and print that attribute in the save view."
# Found by the second review: an override that JavaScript reaches by its
# @:native name, a class used as a value, a value whose type the compiler
# does not know (haxe.DynamicAccess), and a caught exception, whose message
# the browser words.
expect_compile_failure save_effect_native_override "test-negative-static-block/save_effect_native_override/CountedLabel.hx:6: characters 3-10 : WPX6122: The save view \`Main.save\` calls \`CountedLabel.text\`, which writes the static field \`CountedLabel.saves\`. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Keep the value in a block attribute that the edit view sets."
expect_compile_failure save_effect_class_value "test-negative-static-block/save_effect_class_value/Main.hx:15: characters 31-38 : WPX6122: The save view \`Main.save\` uses the class \`Counter\` as a value, through which code can reach its fields by name. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Call the class's functions by name."
expect_compile_failure save_effect_dynamic_access "test-negative-static-block/save_effect_dynamic_access/Main.hx:11: characters 3-40 : WPX6122: The save view \`Main.save\` uses the field \`[]\` of a value whose type the compiler does not know. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Give the value a type."
expect_compile_failure save_effect_catch "test-negative-static-block/save_effect_catch/Main.hx:11: lines 11-16 : WPX6122: The save view \`Main.save\` catches an exception, whose message and moment can differ between browsers. WordPress runs a save view again to check each stored block, so it may only read its props and build markup. Fix: Check the value before using it, instead of catching the error."

# A deprecation's migrate may only read the old attributes, and its
# isEligible the attributes of the block comment (WPX6123), by the same rules
# as a save view: each fixture writes, reads or
# calls something else, also through a helper or a constructor, or changes
# the old attributes' array.
expect_compile_failure eligible_effect_erased_index "test-negative-static-block/eligible_effect_erased_index/Main.hx:17: characters 10-26 : WPX6123: The \`isEligible\` function \`Main.eligible\` of deprecation 0.9.0 calls \`Main.ordinal\`, which uses the field \`_hx_index\` of a value whose type the compiler does not know. WordPress runs it each time it loads the block, so its answer may depend only on the attributes of the block comment. Fix: Give the value a type."
expect_compile_failure eligible_effect_mutable_static "test-negative-static-block/eligible_effect_mutable_static/Main.hx:12: characters 10-20 : WPX6123: The \`isEligible\` function \`Main.eligible\` of deprecation 0.9.0 reads the static variable \`Main.migrateAll\`, which other code can change. WordPress runs it each time it loads the block, so its answer may depend only on the attributes of the block comment. Fix: Make it a \`static final\` of a type that cannot change, or a block attribute."
expect_compile_failure eligible_effect_random "test-negative-static-block/eligible_effect_random/Main.hx:10: characters 10-23 : WPX6123: The \`isEligible\` function \`Main.eligible\` of deprecation 0.9.0 calls \`Math.random\`. WordPress runs it each time it loads the block, so its answer may depend only on the attributes of the block comment. Fix: Decide from the attributes of the block comment only."
expect_compile_failure eligible_effect_static_write "test-negative-static-block/eligible_effect_static_write/Main.hx:12: characters 3-11 : WPX6123: The \`isEligible\` function \`Main.eligible\` of deprecation 0.9.0 writes the static field \`Main.checks\`. WordPress runs it each time it loads the block, so its answer may depend only on the attributes of the block comment. Fix: Decide from the attributes of the block comment only."
expect_compile_failure migrate_effect_browser "test-negative-static-block/migrate_effect_browser/Main.hx:9: characters 17-34 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 runs JavaScript that the compiler cannot see, such as \`js.Browser\` or \`js.Syntax\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_captured_write "test-negative-static-block/migrate_effect_captured_write/Main.hx:21: characters 7-13 : WPX6123: The migration of deprecation 0.9.0 of \`wordpresshx/migrate-effect-captured-write\` writes the variable \`seen\`, which lives outside the function. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Declare the variable inside the function."
expect_compile_failure migrate_effect_changes_old "test-negative-static-block/migrate_effect_changes_old/Main.hx:22: characters 3-77 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Array.sort\` on an array that it did not make. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure migrate_effect_clock "test-negative-static-block/migrate_effect_clock/Main.hx:9: characters 37-47 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 reads the clock or the time zone (\`Date\`). WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_constructor "test-negative-static-block/migrate_effect_constructor/Counted.hx:7: characters 3-9 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 makes a \`Counted\`, whose constructor writes the static field \`Counted.made\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_either_local "test-negative-static-block/migrate_effect_either_local/Main.hx:22: characters 23-32 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 uses an \`EitherType\` that can hide an object behind a different type. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Use a concrete type or handle each case of an enum with a \`switch\`."
expect_compile_failure migrate_effect_enum_index "test-negative-static-block/migrate_effect_enum_index/Main.hx:16: characters 38-51 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Math.random\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_helper "test-negative-static-block/migrate_effect_helper/Labels.hx:5: characters 3-11 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Labels.next\`, which writes the static field \`Labels.issued\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_literal_reassign "test-negative-static-block/migrate_effect_literal_reassign/Main.hx:24: characters 4-22 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Array.push\` on an array that it did not make. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure migrate_effect_local_early "test-negative-static-block/migrate_effect_local_early/Main.hx:22: characters 44-62 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Array.push\` on an array that it did not make. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure migrate_effect_local_escape "test-negative-static-block/migrate_effect_local_escape/Main.hx:22: characters 44-62 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Array.push\` on an array that it did not make. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure migrate_effect_local_store "test-negative-static-block/migrate_effect_local_store/Main.hx:11: characters 3-20 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 writes the static field \`previous\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_not_function "test-negative-static-block/migrate_effect_not_function/Main.hx:24: characters 15-28 : WPX6123: The migration of deprecation 0.9.0 of \`wordpresshx/migrate-effect-not-function\` is not a static function or a function written in place, so the compiler cannot see the code that runs. Fix: Pass a static function by name, as \`migrate: Views.migrate\`."
expect_compile_failure migrate_effect_numeric_argument "test-negative-static-block/migrate_effect_numeric_argument/Main.hx:9: characters 48-61 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Math.random\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_random "test-negative-static-block/migrate_effect_random/Main.hx:9: characters 37-50 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Math.random\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_record_nested "test-negative-static-block/migrate_effect_record_nested/Main.hx:23: characters 3-29 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`Array.push\` on an array that it did not make. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Change a copy made in the function, such as \`values.copy()\`."
expect_compile_failure migrate_effect_record_shallow "test-negative-static-block/migrate_effect_record_shallow/Main.hx:20: characters 3-27 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 writes the field \`labels\` of an object that it did not make. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Build a new object with the fields you need. An array copy still shares the original objects."
expect_compile_failure migrate_effect_static_write "test-negative-static-block/migrate_effect_static_write/Main.hx:11: characters 3-15 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 writes the static field \`Main.migrations\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Compute the result from the old attributes only."
expect_compile_failure migrate_effect_trace "test-negative-static-block/migrate_effect_trace/Main.hx:9: characters 3-8 : WPX6123: The migration \`Main.migrate\` of deprecation 0.9.0 calls \`trace\`. WordPress runs it each time it loads a block stored in that form, so its result may depend only on the old attributes. Fix: Remove the \`trace\` call."

# WordPress passes isEligible the attributes of the block comment as they are
# stored, not the old attributes: its type must say so (WPX6117), and a read
# of an attribute that WordPress does not save in the comment is refused
# (WPX6124).
expect_compile_failure eligible_old_attributes "test-negative-static-block/eligible_old_attributes/Main.hx:34: characters 18-26 : WPX6117: \`isEligible\` takes \`OldCallout\`, but WordPress passes it the attributes of the block comment as they are stored, which hold none of the attributes read from the HTML and may hold values of another type. Fix: Declare it as \`isEligible(comment:CommentAttributes<OldCallout>):Bool\`, with \`CommentAttributes\` from \`wordpress.hx.gutenberg.block\`."
expect_compile_failure eligible_old_html_only "test-negative-static-block/eligible_old_html_only/Main.hx:24: characters 18-26 : WPX6117: \`isEligible\` takes \`LegacyCalloutAttributes\`, but WordPress passes it the attributes of the block comment as they are stored, which hold none of the attributes read from the HTML and may hold values of another type. Fix: Leave \`isEligible\` out: no attribute of \`LegacyCalloutAttributes\` is in the block comment, and WordPress already tries this deprecation when the stored HTML is not what the current save view writes."
expect_compile_failure eligible_other_class "test-negative-static-block/eligible_other_class/Main.hx:35: characters 18-26 : WPX6117: \`isEligible\` must be a function from \`CommentAttributes<OldCallout>\` to \`Bool\`, found \`(comment : wordpress.hx.gutenberg.block.CommentAttributes<sdk061.fixture.CalloutAttributes>) -> Bool\`. Fix: Declare it as \`isEligible(comment:CommentAttributes<OldCallout>):Bool\`, with \`CommentAttributes\` from \`wordpress.hx.gutenberg.block\`."
expect_compile_failure eligible_not_bool "test-negative-static-block/eligible_not_bool/Main.hx:35: characters 18-26 : WPX6117: \`isEligible\` must be a function from \`CommentAttributes<OldCallout>\` to \`Bool\`, found \`(comment : wordpress.hx.gutenberg.block.CommentAttributes<OldCallout>) -> String\`. Fix: Declare it as \`isEligible(comment:CommentAttributes<OldCallout>):Bool\`, with \`CommentAttributes\` from \`wordpress.hx.gutenberg.block\`."
expect_compile_failure eligible_html_attribute "test-negative-static-block/eligible_html_attribute/Main.hx:12: characters 10-22 : WPX6124: \`text\` is read from the block's HTML (\`@:wpSource\`), so WordPress does not save it in the block comment, which \`isEligible\` gets. Fix: Read an attribute that the block comment holds: \`tone\`."
expect_compile_failure eligible_only_html_attributes "test-negative-static-block/eligible_only_html_attributes/Main.hx:10: characters 10-22 : WPX6124: \`text\` is read from the block's HTML (\`@:wpSource\`), so WordPress does not save it in the block comment, which \`isEligible\` gets. Fix: Leave \`isEligible\` out: no attribute of \`LegacyCalloutAttributes\` is in the block comment, and WordPress already tries this deprecation when the stored HTML is not what the current save view writes."
expect_compile_failure eligible_local_attribute "test-negative-static-block/eligible_local_attribute/Main.hx:12: characters 10-23 : WPX6124: \`draft\` is a local attribute (\`@:wpRole\`), so WordPress does not save it in the block comment, which \`isEligible\` gets. Fix: Read an attribute that the block comment holds: \`tone\`."
expect_compile_failure eligible_unknown_attribute "test-negative-static-block/eligible_unknown_attribute/Main.hx:12: characters 10-24 : WPX6124: \`OldCallout\` has no attribute \`colour\`. Fix: Read an attribute that the block comment holds: \`tone\`."
expect_compile_failure eligible_generic_helper "test-negative-static-block/eligible_generic_helper/Main.hx:12: characters 10-22 : WPX6124: cannot tell which attributes \`CommentAttributes<toned.Old>\` has. Fix: Name the attribute class of the deprecation, as in \`CommentAttributes<OldNote>\`."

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
# An enum attribute takes a constructor of its own enum: neither the stored
# string, which would skip the mapping, nor another enum's constructor, nor
# a value that the compiler cannot check.
expect_compile_failure update_enum_string "test-negative-static-block/update_enum_string/Main.hx:22: characters 83-92 : WPX6103: attribute tone expects Tone, found String. Fix: Write one of its constructors, \`Info\` or \`Warning\`."
expect_compile_failure update_enum_other "test-negative-static-block/update_enum_other/Main.hx:26: characters 83-92 : WPX6103: attribute tone expects Tone, found Mood. Fix: Write one of its constructors, \`Info\` or \`Warning\`."
expect_compile_failure update_enum_dynamic_value "test-negative-static-block/update_enum_dynamic_value/Main.hx:22: characters 83-104 : WPX6103: attribute tone expects Tone, found Dynamic. Fix: Write one of its constructors, \`Info\` or \`Warning\`."
expect_compile_failure update_enum_branch "test-negative-static-block/update_enum_branch/Main.hx:22: characters 103-124 : WPX6103: attribute tone expects Tone, found Dynamic. Fix: Write one of its constructors, \`Info\` or \`Warning\`."
expect_compile_failure update_enum_unknown_type "test-negative-static-block/update_enum_unknown_type/Main.hx:22: characters 83-88 : WPX6103: attribute tone expects Tone, found a value of unknown type. Fix: Write one of its constructors, \`Info\` or \`Warning\`."
expect_compile_failure update_enum_item_null "test-negative-static-block/update_enum_item_null/Main.hx:23: characters 91-95 : WPX6103: an item of attribute tones expects Tone, found null. Fix: Write one of its constructors, \`Info\` or \`Warning\`."
# Haxe's own errors, without its line that names a parameter of the emitted call.
expect_compile_failure update_enum_item_other "test-negative-static-block/update_enum_item_other/Main.hx:27: characters 91-100 : Mood should be Tone"
expect_compile_failure update_enum_misspelt "test-negative-static-block/update_enum_misspelt/Main.hx:23: characters 83-89 : Identifier 'Warnin' is not part of Tone (Suggestion: Warning)"
wait_for_checks
for fixture in migrate_effect_record_shallow migrate_effect_numeric_argument save_effect_numeric_private save_effect_numeric_native renamed_legacy_attribute deprecated_api \
  save_effect_int_private save_effect_int_token save_effect_int_shadow migrate_effect_int_argument \
  save_effect_map_callback migrate_effect_map_write save_effect_map_reassigned \
  save_effect_membership_alias save_effect_membership_capture save_effect_membership_shadow migrate_effect_membership_argument \
  save_effect_lambda_has migrate_effect_lambda_has save_effect_lambda_has_argument; do
  if [[ -e "${negative_root}/${fixture}.json" ]]; then
    echo "rejected fixture still emitted a block plan: ${fixture}" >&2
    exit 1
  fi
done
if grep -F -- "For function argument" "${negative_root}"/update_enum_*.txt; then
  echo "an enum attribute error names a parameter of the emitted call" >&2
  exit 1
fi

# Save views written with an unchecked conversion, reflection and the
# dynamic type, which the repository's committed Haxe may not contain
# (scripts/lint/haxe-weak-type-guard.py), so they are written here. The
# check must refuse each: the static type would lie about what runs, or the
# code reaches fields by name.
weak_root="${negative_root}/weak"
weak_header='import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;
'
weak_main() {
  printf '\tstatic function main():Void {\n\t\tStaticBlock.register(CalloutAttributes, {name: "wordpresshx/weak-%s", title: "Negative fixture", category: BlockCategory.Text, edit: CalloutBlock.edit, save: %s});\n\t}\n}\n' "$1" "${2:-save}"
}
# usage: expect_weak_failure <name> <diagnostic>, with the fixture's Main.hx on stdin
expect_weak_failure() {
  local name="$1"
  local diagnostic="$2"
  local root="${weak_root}/${name}"
  mkdir -p "${root}"
  cat >"${root}/Main.hx"
  if (
    cd "${package_root}"
    "${lix_haxe}" profiles/hxx-common.hxml -cp ../build/src -D wordpress_hx_browser_hxx_catalog=static-block \
      -cp "${root}" -cp test/static-block-fixture/src -main Main \
      -D "wordpress_hx_static_block_plan=${root}/plan.json" -js "${root}/out/editor.tsx"
  ) >"${root}.txt" 2>&1; then
    echo "weak save effect fixture unexpectedly compiled: ${name}" >&2
    exit 1
  fi
  if [[ -e "${root}/plan.json" ]]; then
    echo "weak save effect fixture emitted a block plan: ${name}" >&2
    exit 1
  fi
  if ! grep -F -- "${root}/${diagnostic}" "${root}.txt" >/dev/null; then
    echo "weak save effect fixture failed for the wrong reason: ${name}" >&2
    sed -n '1,40p' "${root}.txt" >&2
    exit 1
  fi
}
{
  printf '%s\n' "${weak_header}"
  printf 'class Price {\n\tpublic function toLocaleString():String {\n\t\treturn "fixed";\n\t}\n}\n\n'
  printf 'class Main {\n\tstatic function save(props:SaveProps<CalloutAttributes>):BrowserNode {\n\t\tfinal price:Price = cast 1234.5;\n\t\treturn <p>{price.toLocaleString()}</p>;\n\t}\n\n'
  weak_main conversion
} | expect_weak_failure unchecked_conversion "Main.hx:16: characters 23-34 : WPX6122: The save view \`Main.save\` converts a \`Float\` to \`Price\` without a check, so the methods that run are not the ones the compiler reads."
{
  printf '%s\n' "${weak_header}"
  printf 'class Counter {\n\tpublic static var count = 0;\n}\n\n'
  printf 'class Main {\n\tstatic function save(props:SaveProps<CalloutAttributes>):BrowserNode {\n\t\treturn <p className={Std.string(Reflect.field(Counter, "count"))}>{props.attributes.message}</p>;\n\t}\n\n'
  weak_main reflection
} | expect_weak_failure reflection "Main.hx:14: characters 49-56 : WPX6122: The save view \`Main.save\` uses the class \`Counter\` as a value, through which code can reach its fields by name."
{
  printf '%s\n' "${weak_header}"
  printf 'class Main {\n\tstatic function save(props:SaveProps<CalloutAttributes>):BrowserNode {\n\t\tfinal shout:Dynamic = props.attributes;\n\t\treturn <p>{shout.message.toUpperCase()}</p>;\n\t}\n\n'
  weak_main unknown-call
} | expect_weak_failure unknown_call "Main.hx:11: characters 14-27 : WPX6122: The save view \`Main.save\` uses the field \`message\` of a value whose type the compiler does not know."
# A user-defined inline helper can produce the same call and purity marker as Math.isFinite.
{
  printf '%s\n' "${weak_header}"
  printf 'class Main {\n\t@:pure static inline function matches(v:Float):Bool return js.Syntax.code("isFinite")(v);\n'
  printf '\tstatic function save(props:SaveProps<CalloutAttributes>):BrowserNode {\n\t\tfinal known = matches(0.5);\n\t\treturn <p>{known ? "yes" : "no"}</p>;\n\t}\n\n'
  weak_main inline-number
} | expect_weak_failure inline_number "Main.hx:11: characters 17-29 : WPX6122: The save view \`Main.save\` uses the field \`()\` of a value whose type the compiler does not know."
{
  printf '%s\n' "${weak_header}"
  printf 'class Main {\n\tstatic function save(props:SaveProps<CalloutAttributes>):BrowserNode {\n\t\tfinal value:Float = cast props.attributes;\n\t\tfinal known = Math.isNaN(value);\n\t\treturn <p>{known ? "yes" : "no"}</p>;\n\t}\n\n'
  weak_main numeric-conversion
} | expect_weak_failure numeric_conversion "Main.hx:11: characters 28-33 : WPX6122: The save view \`Main.save\` tests a number whose conversion could run user code."

{
  printf '%s\n' "${weak_header}"
  printf 'class Main {\n\tstatic function save(props:SaveProps<CalloutAttributes>):BrowserNode {\n\t\tfinal alias:Dynamic = props.attributes;\n\t\tfinal value:Float = alias;\n\t\tfinal known = Math.isNaN(value);\n\t\treturn <p>{known ? "yes" : "no"}</p>;\n\t}\n\n'
  weak_main numeric-alias
} | expect_weak_failure numeric_alias "Main.hx:12: characters 28-33 : WPX6122: The save view \`Main.save\` tests a number whose conversion could run user code."
{
  printf '%s\n' "${weak_header}"
  printf 'class Main {\n\tstatic function save(value:Float):BrowserNode {\n\t\treturn <p>{Math.isFinite(value) ? "yes" : "no"}</p>;\n\t}\n\n'
  weak_main callback-conversion '((cast save) : SaveProps<CalloutAttributes>->BrowserNode)'
} | expect_weak_failure callback_conversion "Main.hx:14: characters 178-235 : WPX6122: The save view of \`wordpresshx/weak-callback-conversion\` has a conversion that can hide its parameter type."
{
  printf '%s\n' "${weak_header}"
  printf 'class Main {\n\tstatic function save(props:SaveProps<CalloutAttributes>):BrowserNode {\n\t\tfinal loose:{final attributes:Dynamic;} = props;\n\t\tfinal narrowed:{final attributes:Float;} = loose;\n\t\tfinal known = Math.isNaN(narrowed.attributes);\n\t\treturn <p>{known ? "yes" : "no"}</p>;\n\t}\n\n'
  weak_main numeric-container
} | expect_weak_failure numeric_container "Main.hx:12: characters 28-47 : WPX6122: The save view \`Main.save\` tests a number whose conversion could run user code."

# Save views that the effect check admits, each beside a refused case: an
# override of an abstract method, a list type that names itself, a helper
# that fills an array its caller made, an @:arrayAccess write on an array the
# call made, and a save view and a migration written in place that call a
# macro. The builder types each callback once, so the macro's first
# expansion is the code that the check reads and the registration runs; its
# later expansions read the clock.
checks_root="${negative_root}/save-effect-checks"
mkdir -p "${checks_root}"
(
  cd "${package_root}"
  "${lix_haxe}" \
    profiles/hxx-common.hxml \
    -cp ../build/src \
    -D wordpress_hx_browser_hxx_catalog=static-block \
    -cp test/save-effects-fixture/src \
    -cp test/static-block-fixture/src \
    -main checks.Main \
    -D "wordpress_hx_static_block_plan=${checks_root}/static-block-plan.json" \
    -js "${checks_root}/editor.tsx"
) >"${checks_root}.txt" 2>&1 || {
  echo "the save effect checks fixture did not compile" >&2
  sed -n '1,140p' "${checks_root}.txt" >&2
  exit 1
}
if ! grep -F 'Main.view(props, "first expansion")' "${checks_root}/checks/Main.tsx" >/dev/null \
  || ! grep -F 'CalloutAttributes.migrated("first migration", old.text)' "${checks_root}/checks/Main.tsx" >/dev/null \
  || grep -F 'Date' "${checks_root}/checks/Main.tsx" >/dev/null; then
  echo "the registered save view is not the code that the effect check read" >&2
  exit 1
fi

# DynamicBlock.register: the browser half of a dynamic block. The server
# render function is declared and checked by WordPress.plugin
# (scripts/scaffold/test-plugin-dynamic-block.py).
dynamic_arguments=(-cp test/dynamic-block-fixture/src)
expect_compile_failure dynamic_source_attribute "WPX6121: dynamic block attribute title cannot use @:wpSource" "${dynamic_arguments[@]}"
expect_compile_failure dynamic_float_attribute "WPX6121: dynamic block attribute ratio must be String, Int, Bool, or an enum abstract over String" "${dynamic_arguments[@]}"
expect_compile_failure dynamic_enum_attribute 'test-negative-static-block/dynamic_enum_attribute/Main.hx:13: characters 2-32 : WPX6121: dynamic block attribute tone has the Haxe enum Tone, whose values the server render function cannot take. Fix: Declare `enum abstract Tone(String) {final Info = "info"; final Warning = "warning";}`.' "${dynamic_arguments[@]}"

# An enum abstract over String as an attribute.
expect_compile_failure update_set_string 'WPX6103: attribute tone expects Tone, found String. Fix: Write one of its constants, `Info` or `Warning`.'
expect_compile_failure set_from_string "WPX6016: block attribute enum abstract Tone converts from another type, so it can hold a value that is none of its constants"
expect_compile_failure set_duplicate_word "WPX6016: duplicate block attribute enum wire value info"
expect_compile_failure set_over_int 'test-negative-static-block/set_over_int/Main.hx:16: characters 2-32 : WPX6015: block attribute tone has type `Tone`, which a block cannot store. Fix: Declare `enum abstract Tone(String) {final Info = "info"; final Warning = "warning";}`.'
expect_compile_failure set_nullable 'test-negative-static-block/set_nullable/Main.hx:16: characters 2-38 : WPX6015: block attribute tone has type `Null<Tone>`, which a block cannot store. Fix: Remove `Null`, as in `Tone`: an attribute that a post does not store has its default.'
expect_compile_failure set_nullable_items 'WPX6015: block attribute tones has type `Array<Null<Tone>>`, which a block cannot store. Fix: Remove `Null`, as in `Array<Tone>`'
expect_compile_failure set_default_not_constant 'test-negative-static-block/set_default_not_constant/Main.hx:20: characters 27-38 : WPX6019: the initializer of block attribute tone must be one of its constants, `Info` or `Warning`'
expect_compile_failure select_control_string 'WPX6106: EditAttributes.selectControl edits one value of an enum abstract over String, and attribute title is a String. Fix: Give title a type such as `enum abstract Title(String) {final First = "first";}`'
expect_compile_failure select_control_array 'WPX6106: EditAttributes.selectControl edits one value of an enum abstract over String, and attribute tones is an Array<Tone>. Fix: Write the control yourself, such as one ToggleControl for each value, and set the whole array with `EditAttributes.set(props, {tones: next})`.'
expect_compile_failure dynamic_with_save "WPX6120: unknown field save." "${dynamic_arguments[@]}"

# A field initializer gives an attribute's type and default; it must be a
# literal of a supported type, and @:wpDefault on the same field is an error.
expect_compile_failure initializer_not_literal "test-negative-static-block/initializer_not_literal/Main.hx:8: characters 25-31 : WPX6019: the initializer of block attribute minutes must be a literal or an inline constant: a string, number, Bool, enum constructor, or an array of these" "${dynamic_arguments[@]}"
expect_compile_failure initializer_infinite "test-negative-static-block/initializer_infinite/Main.hx:8: characters 24-29 : WPX6019: the initializer of block attribute factor is 1e309, which is not a finite number" "${dynamic_arguments[@]}"
expect_compile_failure initializer_unsupported_type "test-negative-static-block/initializer_unsupported_type/Main.hx:8: characters 2-37 : WPX6015: block attribute pattern has type \`EReg\`, which a block cannot store. Fix: Use \`String\`, \`Int\`, \`Float\`, \`Bool\`, an enum abstract over \`String\`, or an \`Array\` of one of them." "${dynamic_arguments[@]}"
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
wait_for_checks
echo "SDK-061 ${refused_fixtures} refused fixtures passed"

cp -f "${package_root}/build-tooling/package.json" "${tooling_root}/package.json"
cp -f "${package_root}/build-tooling/package-lock.json" "${tooling_root}/package-lock.json"
cp -f "${package_root}/scripts/run-static-block-playwright.mjs" "${tooling_root}/run-static-block-playwright.mjs"

if [[ "${docker_ready}" == "true" ]]; then
  # Docker needs the mount point: the browser container gets /tooling read-only.
  mkdir -p "${tooling_root}/node_modules"
  container_modules="$(bash "${package_root}/scripts/install-container-tooling.sh")"
  docker run --rm \
    --user "$(id -u):$(id -g)" \
    --tmpfs /tmp:rw,exec,nosuid,nodev \
    -v "${repository_root}:/repo:ro" \
    -v "${build_root}:/work" \
    -v "${replay_root}:/replay" \
    -v "${tooling_root}:/tooling" \
    -v "${container_modules}:/tooling/node_modules:ro" \
    -e "SKIP_WORDPRESS=${skip_wordpress}" \
    -w /tooling \
    "${node_image}" \
    sh -eu -c '
      test "$(node --version)" = "v22.17.0"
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
      # The WordPress lane also loads the blocks with enum attributes.
      if [ "${SKIP_WORDPRESS}" != "true" ]; then
        cd /work
        node /tooling/node_modules/@wordpress/scripts/bin/wp-scripts.js \
          build enum-attributes/editor.tsx \
          --config /repo/packages/gutenberg/build-tooling/webpack.config.cjs \
          --output-path enum-attributes/build
      fi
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
    -v "${container_modules}:/tooling/node_modules:ro" \
    -v "${evidence_root}:/evidence" \
    -w /tooling \
    "${node_image}" \
    sh -eu -c '
      test "$(node --version)" = "v22.17.0"
      # Both at the same time: each writes only below its own root.
      checks=""
      for root in /work /replay; do
        node /repo/packages/gutenberg/scripts/verify-static-block-runtime.mjs \
          "${root}" \
          "${root}/wordpress-plugin/blocks/callout/block.json" \
          "${root}/static-block-plan.json" \
          "${root}/serialization-evidence.json" \
          /repo/packages/gutenberg/test/expected/save-effects.json \
          /repo/packages/gutenberg/test/expected/comment-attributes.json \
          /repo/packages/gutenberg/test/expected/enum-attributes.json &
        checks="${checks} $!"
      done
      for check in ${checks}; do
        wait "${check}"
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
        "${output_root}/serialization-evidence.json" \
        "${package_root}/test/expected/save-effects.json" \
        "${package_root}/test/expected/comment-attributes.json" \
        "${package_root}/test/expected/enum-attributes.json"
    done
    node "${package_root}/scripts/verify-static-block.mjs" \
      "${package_root}" \
      "${build_root}" "${replay_root}" \
      "${build_root}/wordpress-plugin" "${replay_root}/wordpress-plugin" \
      "${evidence_root}/static-block-evidence.json"
  )
fi

if [[ "${skip_wordpress}" != "true" ]]; then
  mkdir -p "${build_root}/wordpress-plugin/enum-attributes"
  cp -Rf "${build_root}/enum-attributes/blocks" "${build_root}/enum-attributes/build" "${build_root}/wordpress-plugin/enum-attributes/"
  "${package_root}/scripts/run-wordpress-static-block-lane.sh" \
    "${build_root}/wordpress-plugin" \
    "${tooling_root}" \
    "${evidence_root}" \
    "${container_modules}"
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
