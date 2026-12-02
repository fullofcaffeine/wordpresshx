#!/usr/bin/env bash
# Server HXX through reflaxe.php, without WordPress.
#
# Compiles fixtures/server-hxx twice and requires identical output, compares
# the generated PHP with a golden reviewed by hand, lints it, checks that no
# parser or UI runtime reaches the output, and requires each compile-negative
# fixture to fail with its diagnostic at its own source line and without
# writing output. test-server-wordpress.sh renders the same PHP in WordPress.
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository_root="$(git -C "${package_root}" rev-parse --show-toplevel)"
fixture_root="${repository_root}/fixtures/server-hxx"
temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
temporary_root="$(mktemp -d "${temporary_parent}/wordpresshx-server-hxx.XXXXXX")"
trap 'rm -rf -- "${temporary_root}"' EXIT

for command_name in php python3; do
	if ! command -v "${command_name}" >/dev/null 2>&1; then
		echo "server HXX gate requires ${command_name}" >&2
		exit 1
	fi
done
# shellcheck source=packages/hxx/scripts/server-hxx-build.sh
source "${package_root}/scripts/server-hxx-build.sh"

first_graph="${temporary_root}/graph-a"
second_graph="${temporary_root}/graph-b"
server_hxx_compile_fixture "${first_graph}"
server_hxx_compile_fixture "${second_graph}"
diff -ru "${first_graph}" "${second_graph}"

generated="${first_graph}/modules/10_server_hxx/8_TodoCard/8_TodoCard.php"
if ! cmp "${fixture_root}/expected/TodoCard.php" "${generated}"; then
	/usr/bin/diff -u "${fixture_root}/expected/TodoCard.php" "${generated}" >&2 || true
	echo "generated server HXX PHP differs from the reviewed golden" >&2
	exit 1
fi
while IFS= read -r generated_php; do
	php -l "${generated_php}" >/dev/null
done < <(find "${first_graph}" -type f -name '*.php' | sort)

if leak_scan_output="$(
	grep -R -n -i -E \
		'tink[._/]hxx|hxx[._/]_internal|coconut|virtual.?dom|component.?registry|template.?resolver' \
		"${first_graph}" 2>&1
)"; then
	printf '%s\n' "${leak_scan_output}" >&2
	echo "compile-time HXX parser or a UI runtime leaked into server output" >&2
	exit 1
else
	leak_scan_status=$?
	if ((leak_scan_status != 1)); then
		printf '%s\n' "${leak_scan_output}" >&2
		echo "server HXX runtime-leak scan failed" >&2
		exit 1
	fi
fi

# expect_compile_failure <fixture> <expected diagnostic text> [extra Haxe arguments...]
expect_compile_failure() {
	local fixture="$1"
	local expected="$2"
	shift 2
	local output_root="${temporary_root}/negative-${fixture}"
	local diagnostic
	local exit_code
	set +e
	diagnostic="$(server_hxx_compile "${fixture_root}/negative/${fixture}" "${output_root}" "$@" 2>&1)"
	exit_code=$?
	set -e
	if ((exit_code == 0)); then
		echo "server HXX negative fixture unexpectedly compiled: ${fixture}" >&2
		exit 1
	fi
	if [[ "${diagnostic}" != *"${expected}"* ]]; then
		printf '%s\n' "${diagnostic}" >&2
		echo "server HXX negative fixture failed for the wrong reason: ${fixture}" >&2
		exit 1
	fi
	if [[ "${diagnostic}" != *"negative/${fixture}/server_hxx/Main.hx:"* ]]; then
		printf '%s\n' "${diagnostic}" >&2
		echo "server HXX diagnostic did not point at the fixture source: ${fixture}" >&2
		exit 1
	fi
	# One problem, one error: no follow-on errors from later passes.
	if [[ "${fixture}" != "not_enabled" ]] \
		&& (($(grep -c -F -- "negative/${fixture}/server_hxx/Main.hx:" <<<"${diagnostic}") != 1)); then
		printf '%s\n' "${diagnostic}" >&2
		echo "server HXX negative fixture reported more than one error: ${fixture}" >&2
		exit 1
	fi
	if [[ -d "${output_root}" ]] && find "${output_root}" -type f -print -quit | grep -q .; then
		echo "server HXX negative fixture wrote partial output: ${fixture}" >&2
		exit 1
	fi
}

expect_compile_failure unknown_element "WPXHXX2000 unknown element <blink>" "${server_hxx_enable[@]}"
expect_compile_failure unknown_attribute "WPXHXX2010 unknown attribute colour on <div>" "${server_hxx_enable[@]}"
expect_compile_failure event_attribute "WPXHXX2011 attribute onclick on <button> is not admitted: event handler" "${server_hxx_enable[@]}"
expect_compile_failure style_attribute "WPXHXX2011 attribute style on <p> is not admitted: style requires the typed InlineStyle" "${server_hxx_enable[@]}"
expect_compile_failure raw_html_attribute "WPXHXX2011 attribute dangerouslySetInnerHTML on <div> is not admitted: raw HTML" "${server_hxx_enable[@]}"
expect_compile_failure raw_html_string_return "String should be wordpress.hx.hxx.ServerMarkup" "${server_hxx_enable[@]}"
expect_compile_failure script_element "WPXHXX2001 <script> is not admitted" "${server_hxx_enable[@]}"
expect_compile_failure url_from_string "WPXHXX2020 href on <a> is a URL position and accepts ValidatedUrl, found String" "${server_hxx_enable[@]}"
expect_compile_failure url_literal_scheme 'WPXHXX2021 URL literal "javascript:alert(1)"' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_backslash "contains whitespace, a control character, or a backslash" "${server_hxx_enable[@]}"
expect_compile_failure text_child_type "WPXHXX2040 element text accepts String, ServerMarkup, or KsesHtml<PostContentPolicy>, found wordpress.hx.output.ValidatedUrl" "${server_hxx_enable[@]}"
expect_compile_failure markup_in_attribute "WPXHXX2030 attribute title accepts String, found wordpress.hx.hxx.ServerMarkup" "${server_hxx_enable[@]}"
# Without ServerHxx.enable(), Haxe itself rejects the unprocessed markup.
expect_compile_failure not_enabled "Markup literals must be processed by a macro"

python3 "${repository_root}/scripts/lint/haxe-weak-type-guard.py" \
	"${package_root}/src" \
	"${fixture_root}"
(
	cd "${repository_root}"
	haxelib run formatter --check -s "${fixture_root}"
)

echo "server HXX lowering through reflaxe.php passed"
