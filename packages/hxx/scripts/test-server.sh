#!/usr/bin/env bash
# Server HXX through reflaxe.php, without WordPress.
#
# Compiles fixtures/server-hxx twice and requires identical output, compares
# the generated PHP with a golden reviewed by hand, lints it, checks that no
# parser or UI runtime reaches the output, and requires each compile-negative
# fixture to fail with exactly one diagnostic, in its own source file, and
# without writing output. test-server-wordpress.sh renders the same PHP in WordPress.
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

for module in TodoCard TodoList TodoForm; do
	generated="${first_graph}/modules/10_server_hxx/8_${module}/8_${module}.php"
	if ! cmp "${fixture_root}/expected/${module}.php" "${generated}"; then
		/usr/bin/diff -u "${fixture_root}/expected/${module}.php" "${generated}" >&2 || true
		echo "generated server HXX PHP differs from the reviewed golden: ${module}" >&2
		exit 1
	fi
done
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
#
# A fixture that needs a declaration outside its source root (an extern, as a
# library would provide) keeps it in negative-support/<fixture>.
expect_compile_failure() {
	local fixture="$1"
	local expected="$2"
	shift 2
	local output_root="${temporary_root}/negative-${fixture}"
	local support=()
	if [[ -d "${fixture_root}/negative-support/${fixture}" ]]; then
		support=(-cp "${fixture_root}/negative-support/${fixture}")
	fi
	# A source that needs a keyword the repository's weak-type guard rejects in
	# tracked .hx files is stored as *.hx.in and staged here as *.hx.
	# TRUSTED_TYPE in it stands for the type that trusted_type names.
	local source_root="${fixture_root}/negative/${fixture}"
	if find "${source_root}" -type f -name '*.hx.in' -print -quit | grep -q .; then
		local staged_root="${temporary_root}/negative/${fixture}"
		mkdir -p "${staged_root}"
		cp -R "${source_root}/." "${staged_root}/"
		while IFS= read -r staged_file; do
			sed "s/TRUSTED_TYPE/${trusted_type:-}/" "${staged_file}" >"${staged_file%.in}"
			rm -f "${staged_file}"
		done < <(find "${staged_root}" -type f -name '*.hx.in')
		source_root="${staged_root}"
	fi
	local diagnostic
	local exit_code
	set +e
	diagnostic="$(server_hxx_compile "${source_root}" "${output_root}" "${support[@]+"${support[@]}"}" "$@" 2>&1)"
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
	if [[ "${fixture}" != "not_enabled" && "${fixture}" != "markup_outside_context" ]] \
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
# A String converts to a ValidatedUrl only outside markup, where a loader gives its record a link that the generated
# adapter checks. Here nothing would check it.
expect_compile_failure url_local_from_string "String should be wordpress.hx.output.ValidatedUrl" "${server_hxx_enable[@]}"
expect_compile_failure url_literal_scheme 'WPXHXX2021 URL literal "javascript:alert(1)"' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_backslash 'Main.hx:10: characters 31-46 : WPXHXX2021 URL literal "/\\evil.test/" contains \ at byte 2, which the URL rule refuses; write it as %5C' "${server_hxx_enable[@]}"
# Url.literal applies the run-time rule (UrlRule.PATTERN): esc_url would delete
# the quote, < or backquote and the %0a or %0D, a browser decodes &#47;, and the
# esc_url of WordPress 6.8 and earlier makes &amp;#47; into &#047;, so each of
# these would reach the page as //other.test/x or another link. The message
# quotes the literal as Haxe source writes it.
expect_compile_failure url_literal_quote 'Main.hx:10: characters 31-49 : WPXHXX2021 URL literal "/\"/other.test/x" contains " at byte 2, which the URL rule refuses; write it as %22' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_less_than 'Main.hx:10: characters 31-48 : WPXHXX2021 URL literal "/</other.test/x" contains < at byte 2, which the URL rule refuses; write it as %3C' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_backquote 'Main.hx:10: characters 31-48 : WPXHXX2021 URL literal "/`/other.test/x" contains ` at byte 2, which the URL rule refuses; write it as %60' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_encoded_line_feed 'Main.hx:10: characters 31-50 : WPXHXX2021 URL literal "/%0a/other.test/x" contains %0a at byte 2, an encoded line break, which the URL rule refuses; remove it' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_encoded_carriage_return 'Main.hx:10: characters 31-39 : WPXHXX2021 URL literal "/%0D/x" contains %0D at byte 2, an encoded line break, which the URL rule refuses; remove it' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_character_reference 'Main.hx:10: characters 31-51 : WPXHXX2021 URL literal "/&#47;other.test/x" contains &# at byte 2, the start of a character reference, which the URL rule refuses; write the character percent-encoded instead' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_encoded_reference 'Main.hx:10: characters 31-55 : WPXHXX2021 URL literal "/&amp;#47;other.test/x" contains &amp;# at byte 2, an escaped character reference, which the URL rule refuses; write the character percent-encoded instead' "${server_hxx_enable[@]}"
# A line feed written as %0A is refused too, so the fix is to remove it. The
# message writes the line feed as \x0A, so that it stays on one line.
expect_compile_failure url_literal_line_feed 'Main.hx:10: characters 31-38 : WPXHXX2021 URL literal "/x\x0Ay" contains the control character U+000A at byte 3, which the URL rule refuses; remove it' "${server_hxx_enable[@]}"
# A wrong start is named before a refused byte after it: writing the quote as
# %22 would not make this URL one that the rule admits.
expect_compile_failure url_literal_scheme_and_quote 'Main.hx:10: characters 31-56 : WPXHXX2021 URL literal "javascript:alert(\"x\")" must start with https://, http://, mailto:, tel:, sms:, a single /, ? or #, or be a PHP file such as index.php' "${server_hxx_enable[@]}"
# A reference at byte 1 is a wrong start too: removing it would not help.
expect_compile_failure url_literal_leading_reference 'Main.hx:10: characters 31-50 : WPXHXX2021 URL literal "&#47;other.test/x" must start with https://, http://, mailto:, tel:, sms:, a single /, ? or #, or be a PHP file such as index.php' "${server_hxx_enable[@]}"
# "/" and 4,096 times "é" (2 bytes each in UTF-8): 8,193 bytes, but 4,097
# characters, which is what Haxe counts in a position.
url_literal_too_long="/$(printf 'é%.0s' $(seq 4096))"
expect_compile_failure url_literal_too_long "Main.hx:11: characters 25-4124 : WPXHXX2021 URL literal \"${url_literal_too_long}\" is 8193 bytes long, more than the 8192 that the URL rule admits; shorten it" "${server_hxx_enable[@]}"
expect_compile_failure text_child_type "WPXHXX2040 element text accepts String, Int, ServerMarkup, BlockContent, PostContent, TemplateTagHtml, RenderedContent, or KsesHtml<PostContentPolicy>, found wordpress.hx.output.ValidatedUrl" "${server_hxx_enable[@]}"
expect_compile_failure markup_in_attribute "WPXHXX2030 attribute title accepts String or Int, found wordpress.hx.hxx.ServerMarkup" "${server_hxx_enable[@]}"
# A block's inner content is written as it is in element text only, and it is
# neither a String nor ServerMarkup: no string becomes it, and it is not markup
# without an element around it.
expect_compile_failure block_content_in_attribute "WPXHXX2030 attribute title accepts String or Int, found wordpress.hx.hxx.BlockContent" "${server_hxx_enable[@]}"
expect_compile_failure block_content_from_string "String should be wordpress.hx.hxx.BlockContent" "${server_hxx_enable[@]}"
expect_compile_failure block_content_as_markup "wordpress.hx.hxx.BlockContent should be wordpress.hx.hxx.ServerMarkup" "${server_hxx_enable[@]}"
expect_compile_failure post_content_in_attribute "WPXHXX2030 attribute title accepts String or Int, found wordpress.hx.hxx.PostContent" "${server_hxx_enable[@]}"
expect_compile_failure post_content_as_markup "wordpress.hx.hxx.PostContent should be wordpress.hx.hxx.ServerMarkup" "${server_hxx_enable[@]}"
# Neither can code that skips type checking, or a native declaration, make one from a string.
expect_compile_failure block_content_untyped "reflaxe.php cannot lower trust: Haxe marked it :has_untyped" "${server_hxx_enable[@]}"
expect_compile_failure block_content_extern_forge "reflaxe.php native global calls used as a value must be declared to return String or a typedef of String, not wordpress.hx.hxx.BlockContent" "${server_hxx_enable[@]}"
expect_compile_failure post_content_from_string "String should be wordpress.hx.hxx.PostContent" "${server_hxx_enable[@]}"
expect_compile_failure post_content_untyped "reflaxe.php cannot lower trust: Haxe marked it :has_untyped" "${server_hxx_enable[@]}"
expect_compile_failure post_content_extern_forge "reflaxe.php native global calls used as a value must be declared to return String or a typedef of String, not wordpress.hx.hxx.PostContent" "${server_hxx_enable[@]}"
# The HTML of a theme's template tag, such as the posts' pagination, is held to the same rules.
expect_compile_failure template_tag_html_in_attribute "WPXHXX2030 attribute title accepts String or Int, found wordpress.hx.hxx.TemplateTagHtml" "${server_hxx_enable[@]}"
expect_compile_failure template_tag_html_as_markup "wordpress.hx.hxx.TemplateTagHtml should be wordpress.hx.hxx.ServerMarkup" "${server_hxx_enable[@]}"
expect_compile_failure template_tag_html_from_string "String should be wordpress.hx.hxx.TemplateTagHtml" "${server_hxx_enable[@]}"
expect_compile_failure template_tag_html_untyped "reflaxe.php cannot lower trust: Haxe marked it :has_untyped" "${server_hxx_enable[@]}"
expect_compile_failure template_tag_html_extern_forge "reflaxe.php native global calls used as a value must be declared to return String or a typedef of String, not wordpress.hx.hxx.TemplateTagHtml" "${server_hxx_enable[@]}"
# So is a post's content from a plugin's loader, which the generated adapter filters or proves before markup gets it.
rendered_content=(-cp ../cli/project-api -cp ../build/src "${server_hxx_enable[@]}")
not_a_string="reflaxe.php supports only String literals, String locals, exact String concatenation, and source-owned static String calls without coercion"
expect_compile_failure rendered_content_in_attribute "WPXHXX2030 attribute title accepts String or Int, found wordpresshx.api.RenderedContent" "${rendered_content[@]}"
expect_compile_failure rendered_content_joined "String should be wordpresshx.api.RenderedContent" "${rendered_content[@]}"
expect_compile_failure rendered_content_decoded "reflaxe.php supports only source-owned String calls in the admitted semantic slice" "${rendered_content[@]}"
expect_compile_failure rendered_content_untyped "reflaxe.php cannot lower trust: Haxe marked it :has_untyped" "${rendered_content[@]}"
expect_compile_failure rendered_content_extern_forge "reflaxe.php native global calls used as a value must be declared to return String or a typedef of String, not wordpresshx.api.RenderedContent" "${rendered_content[@]}"
expect_compile_failure rendered_content_core_abstract "${not_a_string}" "${rendered_content[@]}"
expect_compile_failure dynamic_boolean_attribute "WPXHXX2031 boolean attribute disabled on <button> accepts only true or false literals" "${server_hxx_enable[@]}"
expect_compile_failure url_protocol_relative 'WPXHXX2021 URL literal "//evil.test/" for href on <a> must start with' "${server_hxx_enable[@]}"
# A literal URL attribute has the rule of Url.literal, and the error is at the
# value between its quotes. A refused first byte can only be removed: no URL
# that the rule admits starts with it.
expect_compile_failure url_attribute_whitespace 'Main.hx:9: characters 19-26 : WPXHXX2021 URL literal " /todos" for href on <a> contains a space at byte 1, which the URL rule refuses; remove it' "${server_hxx_enable[@]}"
expect_compile_failure url_attribute_backslash 'Main.hx:9: characters 19-31 : WPXHXX2021 URL literal "/\\evil.test/" for href on <a> contains \ at byte 2, which the URL rule refuses; write it as %5C' "${server_hxx_enable[@]}"
# A space can stand in a URL, but not in a host or around the URL. An author
# writes a literal once, so nothing takes away the space around it.
expect_compile_failure url_literal_space_in_host 'Main.hx:10: characters 31-50 : WPXHXX2021 URL literal "https://a b.test/" contains a space in its host, which the URL rule refuses; remove it' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_space_after 'Main.hx:10: characters 31-36 : WPXHXX2021 URL literal "/x " contains a space at byte 3, which the URL rule refuses; remove it' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_fragment_colon 'Main.hx:10: characters 31-37 : WPXHXX2021 URL literal "#a:b" contains : at byte 3, which would make WordPress discard the link. Write the colon as %3A' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_relative_path 'Main.hx:10: characters 31-41 : WPXHXX2021 URL literal "recipes/" must start with' "${server_hxx_enable[@]}"
# A mailto:, tel: or sms: URL is for a link: a browser cannot load it or send a form to it.
expect_compile_failure url_attribute_contact_in_src 'WPXHXX2024 URL literal "mailto:a@example.test" opens a mail, phone or message program, so src on <img> cannot use it; only the href of an <a> can' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_contact_in_action 'WPXHXX2024 URL literal "tel:+15550100" opens a mail, phone or message program, so action on <form> cannot use it; only the href of an <a> can' "${server_hxx_enable[@]}"
expect_compile_failure url_literal_not_literal "WPXHXX2022 Url.literal requires a string literal" "${server_hxx_enable[@]}"
expect_compile_failure url_literal_interpolated "WPXHXX2022 Url.literal requires a string literal without interpolation" "${server_hxx_enable[@]}"
expect_compile_failure duplicate_attribute "WPXHXX2012 duplicate attribute class on <div>" "${server_hxx_enable[@]}"
expect_compile_failure control_flow "WPXHXX2041 server HXX does not lower switch or let blocks yet" "${server_hxx_enable[@]}"
expect_compile_failure float_text "WPXHXX2040 element text accepts String, Int, ServerMarkup, BlockContent, PostContent, TemplateTagHtml, RenderedContent, or KsesHtml<PostContentPolicy>, found Float" "${server_hxx_enable[@]}"
expect_compile_failure float_attribute "WPXHXX2030 attribute data-count accepts String or Int, found Float" "${server_hxx_enable[@]}"
# A form whose action is a FormAction<T> sends exactly the fields of T, each from
# one control that can send it, and always with post and its own nonce.
expect_compile_failure form_method "WPXHXX2060 a form with a typed action always uses method=\"post\"" "${server_hxx_enable[@]}"
expect_compile_failure form_nested "WPXHXX2060 HTML has no form inside a form" "${server_hxx_enable[@]}"
expect_compile_failure form_inside_plain_form "Main.hx:18: characters 6-10 : WPXHXX2060 HTML has no form inside a form" "${server_hxx_enable[@]}"
expect_compile_failure form_hidden_int_text "WPXHXX2062 the field todo of server_hxx.Due is Int, and this hidden input sends String; give it an Int" "${server_hxx_enable[@]}"
expect_compile_failure form_hidden_int_literal "WPXHXX2062 the field todo of server_hxx.Due is Int, and this hidden input sends the text \"abc\"; give it an Int" "${server_hxx_enable[@]}"
expect_compile_failure form_hidden_int_missing "WPXHXX2062 the field todo of server_hxx.Due is Int, and this hidden input sends no value; give it an Int" "${server_hxx_enable[@]}"
expect_compile_failure form_type_parameter "WPXHXX2061 a typed form needs the form class itself, found the type parameter" "${server_hxx_enable[@]}"
expect_compile_failure form_formaction "WPXHXX2060 formaction would send the form and its nonce to another URL" "${server_hxx_enable[@]}"
expect_compile_failure form_unknown_field "Main.hx:18: characters 29-32 : WPXHXX2061 server_hxx.Due has no field deu; its fields are todo, due, notify" "${server_hxx_enable[@]}"
expect_compile_failure form_dynamic_name "WPXHXX2061 the name of a control in a form that sends server_hxx.Due is a quoted field name" "${server_hxx_enable[@]}"
expect_compile_failure form_checkbox_value "WPXHXX2062 the field notify of server_hxx.Due is Bool, which this <input> cannot send; write <input type=\"checkbox\" name=\"notify\" value=\"1\" aria-label=\"...\"/>" "${server_hxx_enable[@]}"
expect_compile_failure form_int_as_text "WPXHXX2062 the field todo of server_hxx.Due is Int, which this <input> cannot send" "${server_hxx_enable[@]}"
expect_compile_failure form_number_not_required "WPXHXX2062 the field todo of server_hxx.Due is Int, which this <input> cannot send" "${server_hxx_enable[@]}"
# A field whose type is an abstract over Int, such as a post's ID, sends an Int.
expect_compile_failure form_record_hidden_text "WPXHXX2062 the field todo of server_hxx.Due is a record's ID, and this hidden input sends String; give it that ID, such as value={task.id}" "${server_hxx_enable[@]}"
expect_compile_failure form_record_as_text "WPXHXX2062 the field todo of server_hxx.Due is a record's ID, which this <input> cannot send; write <input type=\"hidden\" name=\"todo\" value={...}/> with the ID as its value" "${server_hxx_enable[@]}"
expect_compile_failure form_record_missing "WPXHXX2064 the form sends server_hxx.Due, but has a control for its field todo nowhere between its tags; add <input type=\"hidden\" name=\"todo\" value={...}/> with the ID as its value" "${server_hxx_enable[@]}"
expect_compile_failure form_disabled_field "WPXHXX2062 a browser does not send a disabled control" "${server_hxx_enable[@]}"
expect_compile_failure form_field_twice "WPXHXX2063 the form has more than one control for the field due" "${server_hxx_enable[@]}"
expect_compile_failure form_field_in_loop "WPXHXX2063 the form has more than one control for the field due" "${server_hxx_enable[@]}"
expect_compile_failure form_field_missing "Main.hx:16: characters 11-15 : WPXHXX2064 the form sends server_hxx.Due, but has a control for its field due nowhere between its tags; add <input type=\"text\" name=\"due\" aria-label=\"...\"/>" "${server_hxx_enable[@]}"
expect_compile_failure form_field_on_one_branch "WPXHXX2064 the form sends server_hxx.Due, but has a control for its field due only on some branches of an <if>" "${server_hxx_enable[@]}"
expect_compile_failure form_action_from_string "String should be wordpress.hx.hxx.FormAction<server_hxx.Main>" "${server_hxx_enable[@]}"
# What a screen reader could not name (WCAG 2.2, 1.1.1 and 4.1.2), where the source alone shows it.
expect_compile_failure img_without_alt "Main.hx:11: characters 5-8 : WPXHXX2070 this <img> has no alt" "${server_hxx_enable[@]}"
expect_compile_failure form_input_without_label "Main.hx:14: characters 7-12 : WPXHXX2071 this <input> has no label" "${server_hxx_enable[@]}"
expect_compile_failure form_input_only_placeholder "Main.hx:11: characters 5-10 : WPXHXX2071 this <input> has no label" "${server_hxx_enable[@]}"
expect_compile_failure if_condition_not_bool "WPXHXX2043 <if> condition must be Bool, found String" "${server_hxx_enable[@]}"
# Markup inside a branch or a loop body is checked like any other markup: a
# String still cannot reach a URL position, and a loop body's own errors are
# reported once, at their source.
expect_compile_failure if_branch_url_from_string "WPXHXX2020 href on <a> is a URL position and accepts ValidatedUrl, found String" "${server_hxx_enable[@]}"
expect_compile_failure for_body_url_from_string "WPXHXX2020 href on <a> is a URL position and accepts ValidatedUrl, found String" "${server_hxx_enable[@]}"
expect_compile_failure for_body_unknown_element "WPXHXX2000 unknown element <blink>" "${server_hxx_enable[@]}"
expect_compile_failure for_body_type_error "String has no field missing" "${server_hxx_enable[@]}"
expect_compile_failure for_head_shape "WPXHXX2044 <for> needs {name in list}" "${server_hxx_enable[@]}"
expect_compile_failure for_float_array "WPXHXX2045 server HXX <for> iterates an Array<String>, an Array<Int> or an Array of records, found Array<Float>" "${server_hxx_enable[@]}"
# A record's enum field is not text, and reflaxe.php decides which records a loop
# can read: a field that can be null is refused at its declaration.
expect_compile_failure for_enum_text "WPXHXX2040 element text accepts String, Int, ServerMarkup, BlockContent, PostContent, TemplateTagHtml, RenderedContent, or KsesHtml<PostContentPolicy>, found server_hxx.State" "${server_hxx_enable[@]}"
expect_compile_failure for_rejected_record "reflaxe.php cannot take rows as a list of records: field note is Null<String>" "${server_hxx_enable[@]}"
# The lowered code names the SDK package and Haxe's Std; a local with either
# name would hide it, so that is a clear error instead of a confusing one.
expect_compile_failure for_variable_hides_sdk "WPXHXX2046 a <for> variable cannot be named wordpress" "${server_hxx_enable[@]}"
expect_compile_failure local_hides_std "WPXHXX2046 server HXX cannot be used where a local named std is in scope" "${server_hxx_enable[@]}"

# A project class named Std must not take over Int text: the generated code
# calls Haxe's own std.Std.string, which reflaxe.php writes as a (string) cast.
std_shadow_output="${temporary_root}/positive-std_shadow"
server_hxx_compile "${fixture_root}/positive/std_shadow" "${std_shadow_output}" "${server_hxx_enable[@]}"
if grep -rq "Std::string" "${std_shadow_output}" --include='*.php' || ! grep -rq "(string)" "${std_shadow_output}" --include='*.php'; then
	echo "server HXX Int text used a project class named Std instead of Haxe's Std" >&2
	exit 1
fi
# A loop over an array literal, an Array<Int> and a range prints one item for each value, each escaped.
literal_loop_output="${temporary_root}/positive-for_array_literal"
server_hxx_compile "${fixture_root}/positive/for_array_literal" "${literal_loop_output}" "${server_hxx_enable[@]}"
literal_loop_html="$(php -d error_reporting=-1 -d display_errors=1 -r '
	function esc_html( $text ) { return htmlspecialchars( $text ); }
	function esc_attr( $text ) { return htmlspecialchars( $text ); }
	require $argv[1] . "/bootstrap.php";
	echo Hx_10_server_hxx_4_Main::render( "b" );
' "${literal_loop_output}")"
if [[ "${literal_loop_html}" != '<ul><li class="&lt;a&gt;">&lt;a&gt;</li><li class="b">b</li><li>1*</li><li>2**</li></ul>' ]]; then
	printf '%s\n' "${literal_loop_html}" >&2
	echo "server HXX did not write one item for each value of a loop over a literal" >&2
	exit 1
fi
# URLs that the URL rule admits still compile, and reach esc_url as written.
url_admitted_output="${temporary_root}/positive-url_literal_admitted"
server_hxx_compile "${fixture_root}/positive/url_literal_admitted" "${url_admitted_output}" "${server_hxx_enable[@]}"
for admitted_url in "https://example.test/a?b=c#d" "/path" "#top" "HTTP://EXAMPLE.TEST/A" "/a?b=1&c=2&amp;d=%20%0b" "/café/ünïcödé" \
	"?paged=2" "index.php?p=3" "mailto:a@example.test?subject=Hi there"; do
	if ! grep -rqF "\\esc_url( '${admitted_url}' )" "${url_admitted_output}" --include='*.php'; then
		echo "server HXX did not write the admitted URL literal ${admitted_url} through esc_url" >&2
		exit 1
	fi
done
# A literal attribute has its space as esc_url writes it.
for admitted_href in 'href="/todos?view=all&amp;sort=new#done"' 'href="tel:+1%20555%200100"'; do
	if ! grep -rqF "${admitted_href}" "${url_admitted_output}" --include='*.php'; then
		echo "server HXX did not write the admitted literal URL attribute ${admitted_href}" >&2
		exit 1
	fi
done
# A mailto:, tel: or sms: URL that only PHP knows reaches esc_url in href, and is empty in action and src.
contact_urls="$(php -d error_reporting=-1 -d display_errors=1 -r '
	function esc_html( $text ) { return $text; }
	function esc_attr( $text ) { return $text; }
	function esc_url( $url ) { echo "<", $url, ">"; return $url; }
	require $argv[1] . "/bootstrap.php";
	foreach ( array( "mailto:a@example.test", "TEL:+1 555", "sms:+1", "/tel:1", "?mailto:a" ) as $url ) {
		Hx_10_server_hxx_8_TodoCard::page( "class", "title", $url );
		Hx_10_server_hxx_8_TodoCard::photoForm( $url, $url, "caption", "state" );
		echo "\n";
	}
' "${first_graph}")"
if [[ "${contact_urls}" != $'<mailto:a@example.test><><>\n<TEL:+1 555><><>\n<sms:+1><><>\n</tel:1></tel:1></tel:1>\n<?mailto:a><?mailto:a><?mailto:a>' ]]; then
	printf '%s\n' "${contact_urls}" >&2
	echo "server HXX did not keep mail, phone and message links to href" >&2
	exit 1
fi
# A conditional cannot make a String into markup: each branch must be ServerMarkup.
expect_compile_failure conditional_string_branch "String should be wordpress.hx.hxx.ServerMarkup" "${server_hxx_enable[@]}"
expect_compile_failure namespaced_attribute "WPXHXX2011 attribute xlink:href on <a> is not admitted: namespaced attributes" "${server_hxx_enable[@]}"
expect_compile_failure uppercase_event "WPXHXX2011 attribute onClick on <button> is not admitted: attribute names must be written in lower case" "${server_hxx_enable[@]}"
expect_compile_failure imported_markup "WPXHXX2042 server HXX does not admit imported markup" "${server_hxx_enable[@]}"
expect_compile_failure kses_other_policy "WPXHXX2050 server HXX writes only KsesHtml<PostContentPolicy>, found wordpress.hx.output.KsesHtml<String>" "${server_hxx_enable[@]}"
expect_compile_failure interactivity_directive "WPXHXX2011 attribute data-wp-interactive on <div> is not admitted: WordPress Interactivity API directives" "${server_hxx_enable[@]}"
expect_compile_failure attribute_literal_dollar "WPXHXX2023 attribute href has a quoted value with \$, which HXX does not interpolate" "${server_hxx_enable[@]}"
# Code that skips type checking could make ServerMarkup from any string;
# reflaxe.php rejects every member Haxe marks :has_untyped.
expect_compile_failure untyped_trust "reflaxe.php cannot lower trust: Haxe marked it :has_untyped" "${server_hxx_enable[@]}"
# A cast makes no trusted value either, in a record or as a parameter's default:
# both used to compile, and markup wrote the string as trusted HTML or as a checked link.
for trusted_type in wordpress.hx.output.ValidatedUrl wordpress.hx.hxx.ServerMarkup \
	"wordpress.hx.output.KsesHtml<wordpress.hx.output.PostContentPolicy>" wordpress.hx.hxx.BlockContent \
	wordpress.hx.hxx.PostContent wordpress.hx.hxx.TemplateTagHtml wordpresshx.api.RenderedContent; do
	expect_compile_failure cast_in_record "Main.hx:16: characters 29-39 : reflaxe.php does not take String for server_hxx.Trusted: casts" "${rendered_content[@]}"
	expect_compile_failure cast_as_default "reflaxe.php does not take String for server_hxx.Trusted: casts" "${rendered_content[@]}"
done
# Markup takes no trusted child in a function that Haxe inlines: another value can be there than the one that was checked.
# The first gives the right value; the others gave text of the request in its place.
expect_compile_failure inlined_child "Main.hx:13: characters 10-19 : reflaxe.php does not take wordpress.hx.hxx.ServerMarkup here, because Haxe inlines the function around it" "${server_hxx_enable[@]}"
expect_compile_failure inlined_field "Main.hx:25: characters 10-20 : reflaxe.php does not take wordpress.hx.hxx.ServerMarkup here, because Haxe inlines the function around it" "${server_hxx_enable[@]}"
expect_compile_failure inlined_list "Main.hx:18: characters 10-22 : reflaxe.php does not take slice of Array<String> as " "${server_hxx_enable[@]}"
expect_compile_failure inlined_link "Main.hx:17: characters 10-22 : reflaxe.php does not take wordpress.hx.output.ValidatedUrl here, because Haxe inlines the function around it" "${server_hxx_enable[@]}"
expect_compile_failure inlined_method "Main.hx:35: characters 10-20 : reflaxe.php does not take wordpress.hx.hxx.ServerMarkup here, because Haxe inlines the function around it" "${server_hxx_enable[@]}"
# An application's abstract converts to a type that says nothing about the text inside it.
expect_compile_failure abstract_record "Main.hx:22: characters 21-27 : reflaxe.php does not take server_hxx.Middle for server_hxx.Card:" "${server_hxx_enable[@]}"
expect_compile_failure abstract_link "Main.hx:23: characters 21-27 : reflaxe.php does not take server_hxx.Middle for server_hxx.Card:" "${server_hxx_enable[@]}"
# It can even have the name of the trusted type.
expect_compile_failure own_server_markup "Main.hx:10: characters 10-13 : reflaxe.php does not take own.ServerMarkup for wordpress.hx.hxx.ServerMarkup:" "${server_hxx_enable[@]}"
# The lowering macro is private, so markup is lowered only where the
# declared return type is ServerMarkup.
expect_compile_failure lower_called_directly "Cannot access private field lower" "${server_hxx_enable[@]}"
# An extern declared to return ServerMarkup would turn any string into
# markup; reflaxe.php admits a native value call only when it returns String.
expect_compile_failure extern_markup_forge "reflaxe.php native global calls used as a value must be declared to return String or a typedef of String, not wordpress.hx.hxx.ServerMarkup" "${server_hxx_enable[@]}"
# Without ServerHxx.enable(), or outside a function declared to return
# ServerMarkup, no macro processes the markup and Haxe itself rejects it.
expect_compile_failure not_enabled "Markup literals must be processed by a macro"
expect_compile_failure markup_outside_context "Markup literals must be processed by a macro" "${server_hxx_enable[@]}"

python3 "${repository_root}/scripts/lint/haxe-weak-type-guard.py" \
	"${package_root}/src" \
	"${fixture_root}"
(
	cd "${repository_root}"
	haxelib run formatter --check -s "${fixture_root}"
)

echo "server HXX lowering through reflaxe.php passed"
