#!/usr/bin/env bash
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository_root="$(git -C "${package_root}" rev-parse --show-toplevel)"
fixture_root="${package_root}/test/semantic-matrix"
temporary_root="$(mktemp -d "${TMPDIR:-/tmp}/reflaxe-php-semantics.XXXXXX")"
trap 'rm -rf "${temporary_root}"' EXIT

python3 "${package_root}/scripts/semantic-matrix.py" validate
python3 "${package_root}/scripts/semantic-matrix.py" self-test

compile_fixture() {
	local output_root="$1"
	(
		cd "${package_root}"
		haxe test/semantic-matrix/build.hxml -D "reflaxe_php_output=${output_root}"
	)
}

first_output="${temporary_root}/first"
second_output="${temporary_root}/second"
compile_fixture "${first_output}"
compile_fixture "${second_output}"
diff -ru "${first_output}" "${second_output}"
expected_php_count=0
while IFS= read -r expected_php; do
	relative_php="${expected_php#${fixture_root}/expected/}"
	cmp "${expected_php}" "${first_output}/${relative_php}"
	expected_php_count=$((expected_php_count + 1))
done < <(find "${fixture_root}/expected" -type f -name '*.php' | sort)
generated_php_count="$(find "${first_output}" -type f -name '*.php' | wc -l | tr -d ' ')"
test "${generated_php_count}" = "${expected_php_count}"

(
	cd "${package_root}"
	haxe -cp test/semantic-matrix/src --run semantics.Main
) >"${temporary_root}/haxe.stdout"
cmp "${fixture_root}/expected.stdout" "${temporary_root}/haxe.stdout"

while IFS= read -r generated_php; do
	php -l "${generated_php}" >>"${temporary_root}/php-lint.stdout" 2>>"${temporary_root}/php-lint.stderr"
done < <(find "${first_output}" -type f -name '*.php' | sort)
test ! -s "${temporary_root}/php-lint.stderr"
php -d error_reporting=-1 -d display_errors=1 "${first_output}/bootstrap.php" \
	>"${temporary_root}/php.stdout" 2>"${temporary_root}/php.stderr"
test ! -s "${temporary_root}/php.stderr"
cmp "${fixture_root}/expected.stdout" "${temporary_root}/php.stdout"
cmp "${temporary_root}/haxe.stdout" "${temporary_root}/php.stdout"

php -d error_reporting=-1 -d display_errors=1 -r '
require $argv[1];
try {
	ReflaxePhpStringRuntime::length("\xFF");
	echo "invalid-utf8:accepted\n";
} catch (RuntimeException $error) {
	echo $error->getMessage() === "reflaxe.php String runtime received invalid UTF-8"
		? "invalid-utf8:rejected\n"
		: "invalid-utf8:wrong-error\n";
}
' "${first_output}/runtime/ReflaxePhpStringRuntime.php" \
	>"${temporary_root}/invalid-utf8.stdout" 2>"${temporary_root}/invalid-utf8.stderr"
test ! -s "${temporary_root}/invalid-utf8.stderr"
test "$(<"${temporary_root}/invalid-utf8.stdout")" = "invalid-utf8:rejected"

python3 "${package_root}/scripts/verify-semantic-matrix.py" \
	"${fixture_root}/src" \
	"${first_output}"

assert_compile_negative() {
	local fixture="$1"
	local expected_diagnostic="$2"
	local negative_output="${temporary_root}/negative-${fixture}"
	local stock_stdout="${temporary_root}/stock-negative-${fixture}.stdout"
	local stock_stderr="${temporary_root}/stock-negative-${fixture}.stderr"
	local negative_diagnostic
	local negative_status
	# A fixture may keep library classes, outside its source root, in lib/.
	local library=()
	if [[ -d "${package_root}/test/semantic-matrix/negative/${fixture}/lib" ]]; then
		library=(-cp "test/semantic-matrix/negative/${fixture}/lib")
	fi
	if ! (
		cd "${package_root}"
		haxe "${library[@]+"${library[@]}"}" -cp "test/semantic-matrix/negative/${fixture}/src" --run semantics.Main
	) >"${stock_stdout}" 2>"${stock_stderr}"; then
		printf '%s\n' "$(<"${stock_stderr}")" >&2
		echo "semantic negative fixture is not valid under stock Haxe: ${fixture}" >&2
		exit 1
	fi
	if [[ -s "${stock_stderr}" ]]; then
		printf '%s\n' "$(<"${stock_stderr}")" >&2
		echo "semantic negative fixture wrote stock-Haxe stderr: ${fixture}" >&2
		exit 1
	fi
	set +e
	negative_diagnostic="$(
		cd "${package_root}"
		haxe "test/semantic-matrix/negative/${fixture}/build.hxml" \
			-D "reflaxe_php_output=${negative_output}" 2>&1
	)"
	negative_status=$?
	set -e
	if (( negative_status == 0 )); then
		echo "semantic negative fixture unexpectedly compiled: ${fixture}" >&2
		exit 1
	fi
	if [[ "${negative_diagnostic}" != *"${expected_diagnostic}"* ]]; then
		printf '%s\n' "${negative_diagnostic}" >&2
		echo "semantic negative fixture lost its source diagnostic: ${fixture}" >&2
		exit 1
	fi
	if [[ -d "${negative_output}" ]] && find "${negative_output}" -type f -print -quit | grep -q .; then
		echo "semantic negative fixture emitted partial output: ${fixture}" >&2
		exit 1
	fi
}

# A fixture that needs a keyword the repository's weak-type guard rejects in
# tracked .hx files keeps its source as *.hx.in. This copies it into a
# temporary source root as *.hx, then applies the same checks as
# assert_compile_negative: valid under stock Haxe, rejected by reflaxe.php
# with its source diagnostic, and no partial output. A third argument is the
# text that replaces the line ROUTE of the fixture's Main.hx.
assert_staged_compile_negative() {
	local fixture="$1"
	local expected_diagnostic="$2"
	local route="${3:-}"
	local fixture_dir="${package_root}/test/semantic-matrix/negative/${fixture}"
	local staged_dir="${temporary_root}/staged-${fixture}"
	local staged_root="${staged_dir}/src"
	local negative_output="${temporary_root}/negative-${fixture}"
	local negative_diagnostic
	local negative_status
	mkdir -p "${staged_root}"
	cp -R "${fixture_dir}/src/." "${staged_root}/"
	local library=()
	if [[ -d "${fixture_dir}/lib" ]]; then
		cp -R "${fixture_dir}/lib" "${staged_dir}/"
		library=(-cp "${staged_dir}/lib")
	fi
	while IFS= read -r staged_file; do
		mv -f "${staged_file}" "${staged_file%.in}"
	done < <(find "${staged_dir}" -type f -name '*.hx.in')
	if [[ -n "${route}" ]]; then
		ROUTE="${route}" perl -pi -e 's/^ROUTE$/$ENV{ROUTE}/' "${staged_root}/semantics/Main.hx"
	fi
	if ! (cd "${package_root}" && haxe "${library[@]+"${library[@]}"}" -cp "${staged_root}" --run semantics.Main) >/dev/null 2>"${temporary_root}/stock-${fixture}.stderr" \
		|| [[ -s "${temporary_root}/stock-${fixture}.stderr" ]]; then
		cat "${temporary_root}/stock-${fixture}.stderr" >&2
		echo "staged semantic negative fixture is not valid under stock Haxe: ${fixture}" >&2
		exit 1
	fi
	set +e
	negative_diagnostic="$(
		cd "${package_root}"
		haxe -cp src "${library[@]+"${library[@]}"}" -cp "${staged_root}" -lib reflaxe:4.0.0-beta -main semantics.Main \
			-D "reflaxe_php_output=${negative_output}" \
			-D reflaxe_php_profile=php74-modern-v1 \
			-D "reflaxe_php_source_root=${staged_root}" \
			--macro 'reflaxe.php.compiler.CompilerInit.Start()' 2>&1
	)"
	negative_status=$?
	set -e
	if (( negative_status == 0 )); then
		echo "staged semantic negative fixture unexpectedly compiled: ${fixture}" >&2
		exit 1
	fi
	if [[ "${negative_diagnostic}" != *"${expected_diagnostic}"* ]]; then
		printf '%s\n' "${negative_diagnostic}" >&2
		echo "staged semantic negative fixture lost its source diagnostic: ${fixture}" >&2
		exit 1
	fi
	if [[ -d "${negative_output}" ]] && find "${negative_output}" -type f -print -quit | grep -q .; then
		echo "staged semantic negative fixture emitted partial output: ${fixture}" >&2
		exit 1
	fi
}

assert_compile_negative "non-int-signature" "reflaxe.php supports only Void, Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, and Array<record> method returns"
assert_compile_negative "foreign-static-call" "Main.hx:5: characters 18-31 : reflaxe.php does not compile this use of Std.int; of Std it compiles string of an Int, int of a division or of Math.max and Math.min, and parseInt with ??"
# test/differential/everyday-code runs the forms of ++, +=, loops, switch and
# default arguments that reflaxe.php accepts. These are the ones it refuses,
# each at the author's code and with what to write instead.
assert_compile_negative "increment-read-twice" "Main.hx:9: characters 16-23 : reflaxe.php supports ++ and -- inside a larger expression only where they always run, once, on a local that the rest of the statement does not use; write the change as a statement of its own, such as count++;"
assert_compile_negative "increment-sometimes" "Main.hx:9: characters 29-36 : reflaxe.php supports ++ and -- inside a larger expression only where they always run, once, on a local that the rest of the statement does not use; write the change as a statement of its own, such as count++;"
assert_compile_negative "increment-in-loop-head" "Main.hx:10: characters 21-28 : reflaxe.php does not support ++ and -- in the head of a for loop; give the value to a local before the loop, such as final last = count++; for (index in 0...last)"
assert_compile_negative "increment-in-while-sometimes" "Main.hx:10: characters 18-25 : reflaxe.php supports ++ and -- inside a larger expression only where they always run, once, on a local that the rest of the statement does not use"
assert_compile_negative "do-while-continue" "Main.hx:16: characters 12-23 : reflaxe.php supports ++ and -- in the condition of a do-while loop only when its body has no continue; put the code that continue skips into an if instead"
assert_compile_negative "assignment-value" "Main.hx:10: characters 17-31 : reflaxe.php does not support an assignment as a value; write it as a statement of its own"
assert_compile_negative "compound-changed-target" "Main.hx:10: lines 10-13 : reflaxe.php cannot lower a compound assignment whose value changes its target; compute the value into a local first"
assert_compile_negative "key-value-loop" "Main.hx:10: lines 10-12 : reflaxe.php supports a for loop only over a range of Int, such as for (index in 0...count), or over the elements of a list, such as for (name in names); to number the elements, count in a local of its own"
# foreach goes over the list as it was at the start; Haxe's loop reads the local on each pass.
assert_compile_negative "list-loop-push" "Main.hx:12: characters 16-21 : reflaxe.php cannot loop over sizes while the loop changes it, because Haxe goes on with the changed list and PHP with the list as it was; loop over a copy, such as for (size in sizes.copy())"
assert_compile_negative "literal-loop-changed" "Main.hx:11: characters 17-22 : reflaxe.php cannot loop over an array literal that reads count, because the loop changes it; give the value to a final local of its own before the loop"
assert_compile_negative "record-literal-loop" "Main.hx:14: characters 16-64 : reflaxe.php supports a loop over a list only when it is a list of String, Int or records with final fields, or an array literal of Bool; it cannot loop over a literal of records"
assert_compile_negative "comprehension-range-call" "Main.hx:9: characters 29-40 : reflaxe.php supports a call in the range of a comprehension only through a local; give its value to one first"
assert_compile_negative "later-local-capture" "Main.hx:12: characters 18-50 : reflaxe.php closures read only locals that never change; give the value of mark to a final local of its own and read that"
# Lists and records as results and in locals: test/differential/lists-and-records
# runs what compiles. In Haxe two names share one list; in PHP each has its own
# copy. In each of the first programs a list changes while it may have a second
# name, and Haxe prints what no PHP copy would give.
assert_compile_negative "list-second-name" "Main.hx:12: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-second-name-changed" "Main.hx:11: characters 3-17 : reflaxe.php cannot change same here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-given-back" "Main.hx:12: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-given-back-changed" "Main.hx:11: characters 3-15 : reflaxe.php cannot change same here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-changed-in-next-pass" "Main.hx:13: characters 4-19 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-kept-before-break" "Main.hx:19: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-kept-in-branch" "Main.hx:14: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-inline-given-back" "Main.hx:15: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "int-list-index-shared" "Main.hx:11: characters 3-15 : reflaxe.php cannot change sizes here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "int-list-pop-shared" "Main.hx:11: characters 3-14 : reflaxe.php cannot change sizes here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-loop-given-back" "Main.hx:19: characters 5-27 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "list-kept-by-conditional" "Main.hx:12: characters 3-18 : reflaxe.php cannot change right here, because the list may have another name"
assert_compile_negative "list-chosen-by-conditional-changed" "Main.hx:12: characters 3-19 : reflaxe.php cannot change chosen here, because the list may have another name"
assert_compile_negative "list-kept-by-switch-value" "Main.hx:15: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name"
assert_compile_negative "list-chosen-by-switch-changed" "Main.hx:15: characters 3-19 : reflaxe.php cannot change chosen here, because the list may have another name"
assert_compile_negative "list-kept-in-switch" "Main.hx:19: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name"
assert_compile_negative "list-kept-before-continue" "Main.hx:18: characters 4-19 : reflaxe.php cannot change names here, because the list may have another name"
assert_compile_negative "int-list-index-after-push-in-branch" "Main.hx:13: characters 10-18 : reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant"
assert_compile_negative "list-kept-before-throw" "Main.hx:16: characters 4-19 : reflaxe.php cannot change names here, because the list may have another name"
assert_compile_negative "string-list-index-write" "Main.hx:10: characters 3-17 : reflaxe.php changes the elements of a list only when it is an Array<Int>; a list of String or records only grows, with push"
assert_compile_negative "string-list-pop" "Main.hx:10: characters 3-14 : reflaxe.php changes the elements of a list only when it is an Array<Int>; a list of String or records only grows, with push"
assert_compile_negative "list-null-comparison" "Main.hx:9: characters 10-23 : reflaxe.php does not compare a list or a record with null, because it is never null there; for a list without elements, write names.length == 0"
assert_compile_negative "int-list-loop-index-write" "Main.hx:11: characters 16-21 : reflaxe.php cannot loop over sizes while the loop changes it, because Haxe goes on with the changed list and PHP with the list as it was; a loop does not support pop or a change of an element, so push the new values to another list"
assert_compile_negative "list-loop-assign" "Main.hx:12: characters 16-21 : reflaxe.php cannot loop over names while the loop changes it, because Haxe goes on with the changed list and PHP with the list as it was; loop over a copy, such as for (name in names.copy())"
assert_compile_negative "list-equality" "Main.hx:10: characters 10-23 : reflaxe.php does not compare lists or records, because Haxe asks whether both are one object, and PHP whether they hold the same"
assert_compile_negative "record-equality" "Main.hx:13: characters 10-23 : reflaxe.php does not compare lists or records, because Haxe asks whether both are one object, and PHP whether they hold the same"
assert_compile_negative "list-return-null" "Main.hx:13: characters 10-14 : reflaxe.php supports only a local, an array literal, a comprehension, a copy, or a method's result as a list, never null; for no elements, write []"
assert_compile_negative "int-list-index-replaced" "Main.hx:13: characters 13-21 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? 0, or check the length first, such as if (names.length > 0) ..."
assert_compile_negative "record-local-without-type" "Main.hx:10: characters 3-32 : reflaxe.php cannot keep a record in card: field title is not final; declare it final, because a record is read-only; a literal needs a declared type with final fields, such as typedef Card = {final title:String;} and final card:Card = {title: \"Soup\"};"
assert_compile_negative "record-return-without-type" "Main.hx:9: characters 11-24 : reflaxe.php cannot return a record from card: field title is not final; declare it final"
assert_compile_negative "record-return-wider" "Main.hx:18: characters 10-14 : reflaxe.php passes a record only where a record with exactly the same fields is expected"
# Haxe takes every local for assigned after a break or continue of a do-while.
assert_compile_negative "later-local-break" "Main.hx:15: characters 6-11 : reflaxe.php cannot leave a pass of a do-while loop here, because size may have no value yet; give it one where it is declared"
assert_compile_negative "later-local-continue" "Main.hx:13: characters 5-13 : reflaxe.php cannot leave a pass of a do-while loop here, because size may have no value yet; give it one where it is declared"
assert_compile_negative "later-local-arrow" "Main.hx:14: characters 6-11 : reflaxe.php cannot leave a pass of a do-while loop here, because text may have no value yet; give it one where it is declared"
assert_compile_negative "later-local-value-block" "Main.hx:16: characters 7-15 : reflaxe.php cannot leave a pass of a do-while loop here, because size may have no value yet; give it one where it is declared"
assert_compile_negative "later-nullable-local" "Main.hx:9: characters 3-25 : reflaxe.php supports a local without a value only as an Int, String, Bool, list or record; give note its value where it is declared"
assert_compile_negative "bool-concatenation" "Main.hx:9: characters 21-32 : reflaxe.php converts only an exact Int value to String with Std.string; write a Bool as text yourself"
# Sys.println takes any type; test/differential/printed-values runs what it accepts.
assert_compile_negative "printed-mixed-types" "Main.hx:9: characters 23-32 : reflaxe.php needs a String here, and this is an Int; write it as text, such as Std.string(count)"
assert_compile_negative "printed-bool" "Main.hx:9: characters 15-29 : reflaxe.php supports only String literals, String locals, exact String concatenation, and source-owned static String calls without coercion; write a Bool as text yourself, such as (ready ? \"yes\" : \"no\")"
assert_staged_compile_negative "dynamic-sum-as-text" "Main.hx:13: characters 24-59 : reflaxe.php supports only String literals, String locals, exact String concatenation, and source-owned static String calls without coercion; Haxe checks no type here, so give the result to an Int local first, such as final total:Int = first + second;"
assert_compile_negative "switch-called-in-text" "Main.hx:9: lines 9-13 : reflaxe.php supports a block or a switch inside a larger expression only when it switches over a local and each case is one expression; give the value to a local of its own first"
assert_compile_negative "shadowed-local" "Main.hx:11: characters 4-20 : reflaxe.php requires unique method-local PHP names across Haxe lexical scopes: another size is still in use here, so rename one of them"
assert_compile_negative "closure-parameter-shadowed" "Main.hx:16: characters 5-26 : reflaxe.php requires unique method-local PHP names across Haxe lexical scopes: another text is still in use here, so rename one of them"
assert_compile_negative "closure-parameter-inlined" "Main.hx:19: characters 18-35 : reflaxe.php requires unique method-local PHP names across Haxe lexical scopes: another text is still in use here, so rename one of them"
assert_compile_negative "int-array-switch" "Main.hx:14: characters 10-19 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? 0, or check the length first, such as if (names.length > 0) ..."
assert_compile_negative "nullable-int-default" "Main.hx:8: characters 36-41 : reflaxe.php supports an optional parameter only as an Int, String or Bool with a constant default, such as size:Int = 2, written without a question mark, and limit is not one"
assert_compile_negative "constructor-default" "Main.hx:6: characters 22-30 : reflaxe.php constructors take no optional parameters; give the value of greeting where the object is made"
assert_compile_negative "optional-string-parameter" "Main.hx:12: characters 17-21 : reflaxe.php supports an optional parameter only as an Int, String or Bool with a constant default, such as size:Int = 2, written without a question mark, and note is not one"
assert_compile_negative "constructor-early-use" "Main.hx:14: characters 3-7 : reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static"
assert_compile_negative "constructor-early-return" "Main.hx:14: characters 4-10 : reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static"
assert_compile_negative "constructor-sometimes-set" "Main.hx:12: lines 12-16 : reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static"
assert_compile_negative "constructor-other-branch" "Main.hx:12: lines 12-18 : reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static"
assert_compile_negative "constructor-switch-case" "Main.hx:12: lines 12-19 : reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static"
assert_compile_negative "constructor-loop-set" "Main.hx:12: lines 12-16 : reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static"
assert_compile_negative "constructor-self-read" "Main.hx:13: characters 15-19 : reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static"
assert_compile_negative "constructor-instance-helper" "Main.hx:13: characters 15-21 : reflaxe.php needs every field of an object to have its value before the constructor reads it, calls a method of the object, or returns; set all the fields first, and make a method that computes a field static"
assert_compile_negative "constructor-int-parameter" "Main.hx:12: characters 35-39 : reflaxe.php constructors take only String parameters, and size is Int"
assert_compile_negative "duplicate-parameter" "Main.hx:8: characters 23-24 : reflaxe.php needs another name for each parameter, because PHP does; rename one of the parameters _"
assert_compile_negative "object-parameter" "Main.hx:8: characters 42-47 : reflaxe.php supports only String, Null<String>, Int, Bool, Array<String>, Array<Int>, record, and Array<record> parameters, and label is semantics.Label"
assert_compile_negative "nullable-argument" "Main.hx:5: characters 11-19 : reflaxe.php needs a String here, and this call returns Null<String>, which can be null; return a String from the method, or take Null<String> here"
assert_compile_negative "unused-foreign-call" "Main.hx:10: characters 3-20 : reflaxe.php does not compile this use of Std.parseInt; of Std it compiles string of an Int, int of a division or of Math.max and Math.min, and parseInt with ??"
assert_compile_negative "unused-value" "Main.hx:11: characters 3-38 : reflaxe.php does not support a value that nothing uses as a statement; give it to a local, such as final result = ..., or write a condition as if (ready) show();"
assert_compile_negative "reserved-method-name" "Main.hx:8: lines 8-10 : reflaxe.php cannot emit a method whose name starts with two underscores, which PHP reserves for its own methods; rename __label"
assert_compile_negative "dynamic-array-index" "Main.hx:7: characters 20-33 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? 0, or check the length first, such as if (names.length > 0) ..."
assert_compile_negative "out-of-bounds-array-index" "reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant"
assert_compile_negative "unsupported-array-length" "Main.hx:5: characters 22-34 : reflaxe.php reads the length only of a list of String, Int or records"
assert_compile_negative "array-push-return" "reflaxe.php does not support the result of push; write the push as a statement of its own and read the length after it"
assert_compile_negative "dynamic-array-write" "reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant"
assert_compile_negative "out-of-bounds-array-write" "reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant"
assert_compile_negative "array-write-branch" "reflaxe.php Array<Int> indexed assignment is admitted only as a direct straight-line statement"
assert_compile_negative "array-pop-return" "reflaxe.php Array<Int>.pop return values are not yet admitted"
assert_compile_negative "array-pop-empty" "reflaxe.php Array<Int>.pop requires a compiler-proven non-empty Array<Int> local"
assert_compile_negative "array-pop-branch" "reflaxe.php Array<Int>.pop is admitted only as a direct straight-line statement"
assert_compile_negative "array-pop-removed-index" "reflaxe.php Array<Int> index must be a compiler-proven in-bounds constant"
assert_compile_negative "null-string-call" "reflaxe.php supports only String literals, String locals, exact String concatenation, and source-owned static String calls without coercion"
assert_compile_negative "null-string-predicate-call" "reflaxe.php supports only String literals, String locals, exact String concatenation, and source-owned static String calls without coercion"
assert_compile_negative "nullable-string-ordering" "reflaxe.php supports only Bool literals, Bool locals, comparisons, logical negation, lazy Bool conjunction/disjunction, conditionals, and source-owned static Bool calls"
assert_compile_negative "nullable-string-less-or-equal" "reflaxe.php supports only Bool literals, Bool locals, comparisons, logical negation, lazy Bool conjunction/disjunction, conditionals, and source-owned static Bool calls"
assert_compile_negative "nullable-string-greater" "reflaxe.php supports only Bool literals, Bool locals, comparisons, logical negation, lazy Bool conjunction/disjunction, conditionals, and source-owned static Bool calls"
assert_compile_negative "nullable-string-greater-or-equal" "reflaxe.php supports only Bool literals, Bool locals, comparisons, logical negation, lazy Bool conjunction/disjunction, conditionals, and source-owned static Bool calls"
assert_compile_negative "foreign-string-call" "Main.hx:9: characters 10-30 : reflaxe.php does not compile this use of StringTools.hex; of StringTools it compiles contains, startsWith, endsWith, trim, ltrim, rtrim, replace and lpad"
assert_compile_negative "null-bool-call" "reflaxe.php supports only Bool literals, Bool locals, comparisons, logical negation, lazy Bool conjunction/disjunction, conditionals, and source-owned static Bool calls"
assert_compile_negative "bool-null-equality" "reflaxe.php equality requires exact Bool operands, exact Int operands for !=, or a Null<String> value compared with null"
assert_compile_negative "foreign-bool-call" "Main.hx:5: characters 18-45 : reflaxe.php does not compile this use of StringTools.isSpace; of StringTools it compiles contains, startsWith, endsWith, trim, ltrim, rtrim, replace and lpad"
assert_compile_negative "mutable-instance-field" "reflaxe.php instance fields must be constructor-initialized and immutable after construction"
assert_compile_negative "inherited-instance-layout" "reflaxe.php instance layout does not yet support inheritance or interfaces"
# Classes that call each other compile (test/differential/class-cycles). PHP would need the other
# class of these three while a file loads, so they stay refused.
assert_compile_negative "class-cycle-extends" "Main.hx:13: lines 13-17 : reflaxe.php instance layout does not yet support inheritance or interfaces"
assert_compile_negative "class-cycle-static-value" "Main.hx:4: characters 2-50 : reflaxe.php does not support static variables yet; write a static method that gives the value, such as static function limit():Int return 3;"
assert_compile_negative "class-cycle-init" "Main.hx:14: lines 14-16 : reflaxe.php does not support __init__, because the PHP file of a class only declares it; call a static method from the code that needs it"
# A record class and an enum abstract get no PHP class, so its __init__ could be lost silently.
assert_compile_negative "record-class-init" "Main.hx:13: lines 13-15 : reflaxe.php does not support __init__, because the PHP file of a class only declares it; call a static method from the code that needs it"
assert_compile_negative "enum-abstract-init" "Main.hx:17: lines 17-19 : reflaxe.php does not support __init__, because the PHP file of a class only declares it; call a static method from the code that needs it"
assert_compile_negative "instance-field-initializer" "reflaxe.php instance fields do not yet support declaration initializers"
assert_compile_negative "multiple-closure-parameters" "reflaxe.php supports only required unary String closures with read-only String captures"
assert_compile_negative "non-string-closure-capture" "reflaxe.php supports only required unary String closures with read-only String captures"
assert_compile_negative "nested-string-closure" "reflaxe.php supports only required unary String closures with read-only String captures"
assert_compile_negative "mutable-string-capture" "reflaxe.php closures read only locals that never change; give the value of prefix to a final local of its own and read that"
assert_compile_negative "non-haxe-exception-catch" "reflaxe.php supports exactly one haxe.Exception catch"
assert_compile_negative "non-immediate-exception-throw" "reflaxe.php exception try blocks require one immediate haxe.Exception throw"
assert_compile_negative "catch-local-name-collision" "reflaxe.php requires unique method-local PHP names across Haxe lexical scopes"
assert_compile_negative "superglobal-local-name" "reflaxe.php cannot use _SERVER as a local or parameter name because PHP reserves \$_SERVER as a superglobal"
assert_compile_negative "superglobal-parameter-name" "reflaxe.php cannot use _GET as a local or parameter name because PHP reserves \$_GET as a superglobal"
assert_compile_negative "macro-this-parameter" "Main.hx:9: characters 1-8 : reflaxe.php cannot use this as a local or parameter name because PHP reserves \$this for the current object"
assert_compile_negative "macro-this-local" "Main.hx:7: characters 1-8 : reflaxe.php cannot use this as a local or parameter name because PHP reserves \$this for the current object"
assert_compile_negative "macro-this-closure-parameter" "Main.hx:8: characters 1-8 : reflaxe.php cannot use this as a local or parameter name because PHP reserves \$this for the current object"
assert_compile_negative "case-insensitive-method-clash" "reflaxe.php cannot emit methods label and Label in one class because PHP method names ignore letter case"
assert_compile_negative "case-insensitive-class-clash" "because PHP class names ignore letter case"
assert_compile_negative "nullable-int-local" "reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program"
assert_compile_negative "mutable-nullable-string" "reflaxe.php supports assignment only to Int, String, Bool, list, and record locals or proven Array<Int> indices"
assert_compile_negative "nullable-int-return" "reflaxe.php supports only Void, Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, and Array<record> method returns"
assert_compile_negative "operator-abstract-over-int" "reflaxe.php supports only Void, Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, and Array<record> method returns"
assert_compile_negative "int32-abstract-over-int" "reflaxe.php supports only Void, Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, and Array<record> method returns"
assert_compile_negative "enum-abstract-over-int" "reflaxe.php supports only Void, Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, and Array<record> method returns"
assert_compile_negative "conversion-abstract-over-int" "reflaxe.php supports only Void, Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, and Array<record> method returns"
assert_compile_negative "abstract-member-method" "Main.hx:15: lines 15-17 : reflaxe.php does not support member methods on abstracts declared in the application source root"
assert_staged_compile_negative "untyped-method" "Main.hx:18: lines 18-20 : reflaxe.php cannot lower label: Haxe marked it :has_untyped"
assert_staged_compile_negative "untyped-local" "Main.hx:8: lines 8-11 : reflaxe.php cannot lower main: Haxe marked it :has_untyped"
assert_compile_negative "uint-signature" "reflaxe.php supports only Void, Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, and Array<record> method returns"
assert_compile_negative "nullable-typedef-int-local" "reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program"
assert_compile_negative "recursive-typedef-local" "Main.hx:8: characters 3-25 : reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program"
assert_compile_negative "recursive-typedef-parameter" "Main.hx:7: characters 23-29 : reflaxe.php supports only String, Null<String>, Int, Bool, Array<String>, Array<Int>, record, and Array<record> parameters, and nested is semantics.Rec"
assert_compile_negative "recursive-abstract-local" "Main.hx:8: characters 3-26 : reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program"
assert_compile_negative "nullable-string-return-from-string-method" "Main.hx:11: characters 10-17 : reflaxe.php cannot return a Null<String> value from a function declared String"
assert_compile_negative "nullable-string-return-from-string-closure" "Main.hx:13: characters 12-19 : reflaxe.php cannot return a Null<String> value from a function declared String"
assert_compile_negative "float-subtraction" "reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program"
assert_compile_negative "float-multiplication" "reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program"
assert_compile_negative "float-ordering" "reflaxe.php supports only Bool literals, Bool locals, comparisons, logical negation, lazy Bool conjunction/disjunction, conditionals, and source-owned static Bool calls"
assert_compile_negative "float-inequality" "reflaxe.php equality requires exact Bool operands, exact Int operands for !=, or a Null<String> value compared with null"
assert_compile_negative "float-negation" "reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program"
assert_compile_negative "zero-int-remainder" "Main.hx:5: characters 10-16 : reflaxe.php divides only Int values, by a number that surely is not 0, because Haxe and PHP do different things with 0; check it first, such as if (total == 0) return 0; or total > 0 ? Std.int(part / total) : 0, with a number that the method does not assign again; for floor, ceil and round, check that it is above 0"
assert_compile_negative "float-remainder" "reflaxe.php supports only locals of type Int, Bool, String, Null<String>, Array<String>, Array<Int>, record, Array<record>, and classes of the program"
assert_compile_negative "runtime-divisor-int-division" "Main.hx:5: characters 10-34 : reflaxe.php divides only Int values, by a number that surely is not 0, because Haxe and PHP do different things with 0; check it first, such as if (total == 0) return 0; or total > 0 ? Std.int(part / total) : 0, with a number that the method does not assign again; for floor, ceil and round, check that it is above 0"
assert_compile_negative "zero-int-division" "Main.hx:5: characters 10-25 : reflaxe.php divides only Int values, by a number that surely is not 0, because Haxe and PHP do different things with 0; check it first, such as if (total == 0) return 0; or total > 0 ? Std.int(part / total) : 0, with a number that the method does not assign again; for floor, ceil and round, check that it is above 0"
assert_compile_negative "overflow-int-division" "reflaxe.php constant Int division must produce a signed 32-bit result"
assert_compile_negative "float-int-division" "Main.hx:5: characters 20-44 : reflaxe.php divides only Int values, by a number that surely is not 0, because Haxe and PHP do different things with 0; check it first, such as if (total == 0) return 0; or total > 0 ? Std.int(part / total) : 0, with a number that the method does not assign again; for floor, ceil and round, check that it is above 0"
# Shapes next to the text-building slice (test/differential/string-building)
# that stay rejected: a method does not change a list it takes, and an index
# may be outside the list.
assert_compile_negative "string-array-push" "Main.hx:11: characters 3-21 : reflaxe.php cannot change values here, because the list may have another name: Haxe would change it under both names, and PHP only under this one. Change a list in the method that makes it, before another name has it, or change a copy of it, such as final own = values.copy();"
assert_compile_negative "string-array-index" "Main.hx:11: characters 10-19 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? \"\", or check the length first, such as if (names.length > 0) ..."
# Only the exact comprehension Haxe types as one loop is admitted: not a
# guarded one, and not one whose text reads a local the closure could not copy.
assert_compile_negative "comprehension-nullable-capture" "Main.hx:12: characters 10-64 : reflaxe.php supports only an array comprehension"
# The closure copies what the text reads, so it may read only values that
# cannot change: not this (the build keeps Haxe from unrolling the loop over
# a literal, so the comprehension reaches the check), an object, or a closure.
assert_compile_negative "comprehension-this-capture" "Main.hx:18: characters 10-55 : reflaxe.php supports only an array comprehension"
assert_compile_negative "comprehension-object-capture" "Main.hx:12: characters 10-54 : reflaxe.php supports only an array comprehension"
assert_compile_negative "comprehension-closure-capture" "Main.hx:14: characters 10-45 : reflaxe.php supports only an array comprehension"
# Haxe and PHP write Bool (and Float and null) as different text.
assert_compile_negative "std-string-bool" "Main.hx:11: characters 20-37 : reflaxe.php converts only an exact Int value to String with Std.string"
# PHP evaluates implode's separator before the array; a call could reorder output.
assert_compile_negative "join-call-separator" "Main.hx:11: characters 10-37 : reflaxe.php Array<String>.join requires a String literal or String local separator"
assert_compile_negative "int-array-join" "Main.hx:6: characters 15-31 : reflaxe.php joins only Array<String> values"
# A conditional's branches are checked like any String position.
assert_compile_negative "nullable-conditional-branch" "Main.hx:7: characters 37-44 : reflaxe.php supports only String literals, String locals"
assert_compile_negative "float-string-parameter" "Main.hx:10: characters 44-49 : reflaxe.php supports only String, Null<String>, Int, Bool, Array<String>, Array<Int>, record, and Array<record> parameters, and ratio is Float"
# Records (test/differential/records) are read-only: each field is final,
# required, plainly named, and of a supported scalar type, also when the record
# extends another structure. A field problem is reported at the field's
# declaration whether the call or the declaration is checked first
# (record-optional-field and record-nullable-field declare the function
# before main).
assert_compile_negative "record-mutable-field" "Main.hx:4: characters 2-19 : reflaxe.php cannot take card as a record parameter: field title is not final"
assert_compile_negative "record-method-field" "Main.hx:5: characters 2-26 : reflaxe.php cannot take card as a record parameter: field label is a method"
assert_compile_negative "record-unsupported-field-type" "Main.hx:5: characters 2-20 : reflaxe.php cannot take card as a record parameter: field ratio has type Float"
assert_compile_negative "record-nested-field" "Main.hx:9: characters 2-22 : reflaxe.php cannot take card as a record parameter: field author has type semantics.Author"
assert_compile_negative "record-optional-field" "Main.hx:5: characters 13-31 : reflaxe.php cannot take card as a record parameter: field note is optional"
assert_compile_negative "record-nullable-field" "Main.hx:5: characters 2-26 : reflaxe.php cannot take card as a record parameter: field note is Null<String>"
assert_compile_negative "record-nullable-abstract-field" "Main.hx:7: characters 2-24 : reflaxe.php cannot take card as a record parameter: field link is Null<semantics.Link>, and a record field cannot hold null"
assert_compile_negative "record-native-field" "Main.hx:4: characters 22-41 : reflaxe.php cannot take card as a record parameter: field title is renamed with @:native"
assert_compile_negative "record-extended-mutable-field" "Main.hx:4: characters 2-19 : reflaxe.php cannot take card as a record parameter: field title is not final"
# A record value is an object literal or a record parameter with exactly the
# parameter's fields. Haxe also accepts a record with more fields; PHP and
# PHPStan would too, but it stays rejected conservatively, so each record's
# PHP array holds exactly the keys its type declares. Haxe accepts null too.
assert_compile_negative "record-wider-argument" "Main.hx:21: characters 23-27 : reflaxe.php passes a record only where a record with exactly the same fields is expected"
assert_compile_negative "record-null-argument" "Main.hx:9: characters 27-31 : reflaxe.php supports only an object literal, a local, or a method's result as a record value, never null"
# A record class (test/differential/record-classes) is a final @:structInit
# class that holds only public final String, Int, Bool, and closed enum abstract fields, with
# constant initializers and the constructor @:structInit generates, whose body
# only stores each parameter in its field. Another @:structInit class that a
# method takes as a parameter is refused at the member at fault; one that no
# method takes stays an ordinary class (Greeter in the differential fixture).
assert_compile_negative "record-class-mutable-field" "Main.hx:4: characters 2-28 : reflaxe.php cannot take card as a record parameter: field title is not final"
assert_compile_negative "record-class-method-field" "Main.hx:6: lines 6-8 : reflaxe.php cannot take card as a record parameter: field label is a method"
assert_compile_negative "record-class-not-final" "Main.hx:3: lines 3-5 : reflaxe.php cannot take card as a record parameter: class Card is not final"
assert_compile_negative "record-class-interface" "Main.hx:5: lines 5-7 : reflaxe.php cannot take card as a record parameter: class Card extends or implements another type"
assert_compile_negative "record-class-constructor" "Main.hx:3: lines 3-9 : reflaxe.php cannot take card as a record parameter: class Card declares its own constructor"
assert_compile_negative "record-class-type-parameter" "Main.hx:3: lines 3-5 : reflaxe.php cannot take card as a record parameter: class Box has type parameters"
assert_compile_negative "record-class-static-field" "Main.hx:3: lines 3-7 : reflaxe.php cannot take card as a record parameter: class Card has the static member LIMIT"
assert_compile_negative "record-class-private-field" "Main.hx:4: characters 2-21 : reflaxe.php cannot take card as a record parameter: field secret is private"
assert_compile_negative "record-class-float-field" "Main.hx:5: characters 2-27 : reflaxe.php cannot take card as a record parameter: field ratio has type Float"
assert_compile_negative "record-class-nested-field" "Main.hx:9: characters 2-29 : reflaxe.php cannot take card as a record parameter: field author has type semantics.Author"
assert_compile_negative "record-class-nullable-field" "Main.hx:5: characters 2-39 : reflaxe.php cannot take card as a record parameter: field note is Null<String>"
assert_compile_negative "record-class-native-field" "Main.hx:4: characters 22-50 : reflaxe.php cannot take card as a record parameter: field title is renamed with @:native"
assert_compile_negative "record-class-computed-initializer" "Main.hx:4: characters 23-39 : reflaxe.php cannot take card as a record parameter: field title is initialized with an expression that is not a constant of its type"
# A record class is declared in the source root: a compilation server types a
# library module once, so its constructor would read differently warm and cold.
# A default of an enum abstract is one of its constants.
assert_staged_compile_negative "record-class-enum-other-value" "Main.hx:9: characters 31-42 : reflaxe.php cannot take card as a record parameter: field status is initialized with an expression that is not a constant of its type"
# It has no PHP class, so @:native would rename nothing.
assert_compile_negative "record-class-outside-source-root" "LibCard.hx:4: lines 4-6 : reflaxe.php cannot take card as a record parameter: class LibCard is declared outside the source root"
# An out-of-line method and an inline conversion still prevent a library
# abstract from crossing the same boundaries as an inline query.
assert_compile_negative "library-abstract-member-record-field" "Main.hx:5: characters 2-21 : reflaxe.php cannot take entry as a record parameter: field content has type semantics.Html, and a record field must be String, Int, Bool, an abstract without members over one of those types, a library abstract over String with only inline instance methods and no conversion functions, or an enum abstract over String or Int whose values are its constants"
assert_compile_negative "library-abstract-member-parameter" "Main.hx:11: characters 33-40 : reflaxe.php supports only String, Null<String>, Int, Bool, Array<String>, Array<Int>, record, and Array<record> parameters, and content is semantics.Html"
assert_compile_negative "record-class-native-class" "Main.hx:3: lines 3-5 : reflaxe.php cannot take card as a record parameter: class Card is renamed with @:native"
assert_compile_negative "record-class-superclass" "Main.hx:5: lines 5-7 : reflaxe.php cannot take card as a record parameter: class Card extends or implements another type"
assert_compile_negative "record-class-optional-field" "Main.hx:5: characters 13-38 : reflaxe.php cannot take card as a record parameter: field note is optional"
assert_compile_negative "record-class-no-fields" "Main.hx:3: characters 20-33 : reflaxe.php cannot take card as a record parameter: class Card has no fields"
# @:compilerGenerated alone does not make a constructor the generated one: its
# body must only store each parameter in its field, or a literal would skip it.
assert_compile_negative "record-class-forged-constructor" "Main.hx:4: lines 4-10 : reflaxe.php cannot take card as a record parameter: class Card declares its own constructor"
# A record class value is never null.
assert_compile_negative "record-class-nullable-parameter" "Main.hx:8: characters 30-34 : reflaxe.php supports only String, Null<String>, Int, Bool, Array<String>, Array<Int>, record, and Array<record> parameters, and card is Null<semantics.Card>"
# A record class value goes only where its own
# class is expected. A literal's null leaves a field at its initializer, which
# a field without one does not have. Haxe evaluates a literal's values in the
# order they are written; a PHP array literal evaluates them in field order,
# so values that call code must be written in field order.
assert_compile_negative "record-class-as-structure" "Main.hx:20: characters 23-27 : reflaxe.php passes a record class value only where that class is expected"
assert_compile_negative "record-class-null-without-default" "Main.hx:9: characters 35-39 : reflaxe.php record class field title has no initializer, so its literal must give it a value"
assert_compile_negative "record-class-reordered-literal" "Main.hx:10: characters 27-80 : reflaxe.php lowers a record class literal whose values call code only when it names the fields in the class's declaration order"
# A list of records (test/differential/record-lists) is an Array of records,
# read in a loop or for its length, and changed only by the method that made it.
assert_compile_negative "record-list-nested-field" "Main.hx:9: characters 2-22 : reflaxe.php cannot take cards as a list of records: field author has type semantics.Author"
assert_compile_negative "record-list-array-field" "Main.hx:5: characters 2-27 : reflaxe.php cannot take cards as a list of records: field tags has type Array<String>"
assert_compile_negative "record-list-index" "Main.hx:15: characters 10-18 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? none, or check the length first, such as if (names.length > 0) ..."
assert_compile_negative "record-list-push" "Main.hx:15: characters 3-29 : reflaxe.php cannot change cards here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "record-list-push-value" "Main.hx:15: characters 21-47 : reflaxe.php cannot change cards here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "record-list-index-write" "Main.hx:15: characters 3-28 : reflaxe.php cannot change cards here, because the list may have another name: Haxe would change it under both names, and PHP only under this one."
assert_compile_negative "record-list-null-argument" "Main.hx:9: characters 29-33 : reflaxe.php supports only a local, an array literal, a comprehension, a copy, or a method's result as a list, never null; for no elements, write []"
# A record's field may be a closed enum abstract: over String or Int
# themselves (not over an abstract, such as a brand type), converting from
# nothing, with literal constants and only inline methods, none of them
# untyped. Haxe inlines its constants as `cast "value"` and its inline
# toString as `cast value`; reflaxe.php lowers a constant of the abstract and
# a conversion of a value to String or Int itself, compares two values of the
# same abstract, and compiles no class for the abstract. An open abstract in
# the source root is refused at its declaration; one outside it (lib/), as a
# library's would be, is refused by the field rule.
assert_compile_negative "enum-open-field" "Main.hx:5: characters 2-22 : reflaxe.php cannot take card as a record parameter: field status has type semantics.Status: enum abstract semantics.Status converts from String, so it can hold a value that is none of its constants"
assert_compile_negative "enum-float-field" "Main.hx:5: characters 2-20 : reflaxe.php cannot take card as a record parameter: field ratio has type semantics.Ratio: enum abstract semantics.Ratio is over Float, and a record holds an enum abstract only over String or Int"
assert_compile_negative "enum-method-call" "Main.hx:3: lines 3-10 : reflaxe.php compiles an enum abstract only when it is closed (over String or Int, converting from nothing, with literal constants and inline methods): enum abstract semantics.Status has the member label, which is neither one of its constants nor an inline method"
assert_compile_negative "enum-open-in-source-root" "Main.hx:3: lines 3-5 : reflaxe.php compiles an enum abstract only when it is closed (over String or Int, converting from nothing, with literal constants and inline methods): enum abstract semantics.Status converts from String"
assert_compile_negative "enum-over-abstract" "Main.hx:7: lines 7-9 : reflaxe.php compiles an enum abstract only when it is closed (over String or Int, converting from nothing, with literal constants and inline methods): enum abstract semantics.Badge is over semantics.Markup"
assert_staged_compile_negative "enum-untyped-constant" "Main.hx:6: lines 6-9 : reflaxe.php compiles an enum abstract only when it is closed (over String or Int, converting from nothing, with literal constants and inline methods): enum abstract semantics.Kind has the member Raw, which Haxe marked :has_untyped"
assert_staged_compile_negative "enum-untyped-method" "Main.hx:5: lines 5-11 : reflaxe.php compiles an enum abstract only when it is closed (over String or Int, converting from nothing, with literal constants and inline methods): enum abstract semantics.Kind has the member markup, which Haxe marked :has_untyped"
assert_staged_compile_negative "enum-to-abstract" "Main.hx:23: characters 35-49 : reflaxe.php supports only String literals, String locals, exact String concatenation"
assert_compile_negative "enum-concatenation" "Main.hx:20: characters 10-34 : reflaxe.php String concatenation accepts only String and Int operands"
assert_compile_negative "enum-parameter" "Main.hx:18: characters 31-37 : reflaxe.php supports only String, Null<String>, Int, Bool, Array<String>, Array<Int>, record, and Array<record> parameters, and status is semantics.Status"
# The functions of Haxe's standard library: the uses that PHP would answer otherwise.
assert_compile_negative "null-coalescing-assignment" "Main.hx:9: characters 3-19 : reflaxe.php supports assignment only to Int, String, Bool, list, and record locals or proven Array<Int> indices"
assert_compile_negative "list-insert" "Main.hx:10: characters 3-23 : reflaxe.php does not compile this use of Array.insert; of Array it compiles length, push, copy, join, contains, indexOf, concat, slice, map, filter, reverse and sort"
assert_compile_negative "comprehension-guard-order" "Main.hx:9: characters 52-61 : reflaxe.php cannot call methods of the program both in the condition and in the element, because PHP would call them in another order; push each element in a for loop"
assert_compile_negative "map-method-reference" "Main.hx:9: characters 10-24 : reflaxe.php supports map and filter only with a function literal that gives one value, such as names.map(name -> label(name)); for more code than that, push each element in a for loop"
assert_compile_negative "list-element-other-side" "Main.hx:9: characters 30-38 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? \"\", or check the length first, such as if (names.length > 0) ..."
assert_compile_negative "list-element-replaced-list" "Main.hx:12: characters 11-19 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? \"\", or check the length first, such as if (names.length > 0) ..."
assert_compile_negative "list-element-do-while" "Main.hx:11: characters 12-20 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? \"\", or check the length first, such as if (names.length > 0) ..."
assert_compile_negative "list-element-before-start" "Main.hx:9: characters 33-45 : reflaxe.php cannot tell that the list has this element, and outside the list Haxe gives null, and PHP a warning too; write what counts then, such as names[0] ?? \"\", or check the length first, such as if (names.length > 0) ..."
assert_compile_negative "list-contains-record" "Main.hx:15: characters 25-28 : reflaxe.php looks for a value only in a list of String or Int; look for a field of a record in a loop, such as for (card in cards) if (card.id == id) return true;"
assert_compile_negative "list-contains-order" "Main.hx:9: characters 10-31 : reflaxe.php evaluates these values in another order than Haxe, which their method calls could show; give this one to a local first"
assert_compile_negative "list-index-of-start" "Main.hx:9: characters 15-36 : reflaxe.php supports indexOf only from the start; search in the rest, and add its start to a place that is found, such as final found = text.substr(3).indexOf(\"-\"); final place = found == -1 ? -1 : found + 3;"
assert_compile_negative "list-reverse-parameter" "Main.hx:9: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one. Change a list in the method that makes it, before another name has it, or change a copy of it, such as final own = names.copy();"
assert_compile_negative "list-sort-second-name" "Main.hx:12: characters 3-56 : reflaxe.php cannot change sorted here, because the list may have another name: Haxe would change it under both names, and PHP only under this one. Change a list in the method that makes it, before another name has it, or change a copy of it, such as final own = sorted.copy();"
assert_compile_negative "list-slice-then-shared" "Main.hx:11: characters 3-18 : reflaxe.php cannot change names here, because the list may have another name: Haxe would change it under both names, and PHP only under this one. Change a list in the method that makes it, before another name has it, or change a copy of it, such as final own = names.copy();"
assert_compile_negative "sort-ties" "Main.hx:10: characters 3-44 : reflaxe.php cannot sort here with Array.sort, because Haxe leaves elements that compare as equal in no certain order; write haxe.ds.ArraySort.sort(names, ...), which keeps them in the order they had"
assert_compile_negative "sort-no-order" "Main.hx:10: characters 14-38 : reflaxe.php sorts only with a function literal that compares the same value of both elements, calls no method of the program, and gives 0 when they are equal, such as (a, b) -> a.count - b.count, or (a, b) -> a < b ? -1 : a > b ? 1 : 0"
assert_compile_negative "loop-list-reverse" "Main.hx:11: characters 16-21 : reflaxe.php cannot loop over names while the loop changes it, because Haxe goes on with the changed list and PHP with the list as it was; loop over a copy, such as for (name in names.copy())"
assert_compile_negative "parse-int-without-default" "Main.hx:9: characters 10-28 : reflaxe.php cannot keep or return the result of Std.parseInt, because it may be null; say what counts for a text without a number, such as Std.parseInt(text) ?? 0"
assert_compile_negative "parse-int-local" "Main.hx:9: characters 3-36 : reflaxe.php cannot keep or return the result of Std.parseInt, because it may be null; say what counts for a text without a number, such as Std.parseInt(text) ?? 0"
assert_compile_negative "ceil-negative-divisor" "Main.hx:9: characters 22-45 : reflaxe.php divides only Int values, by a number that surely is not 0, because Haxe and PHP do different things with 0; check it first, such as if (total == 0) return 0; or total > 0 ? Std.int(part / total) : 0, with a number that the method does not assign again; for floor, ceil and round, check that it is above 0"
assert_compile_negative "float-max" "Main.hx:9: characters 34-37 : reflaxe.php supports Math.max and Math.min only for Int values, inside Std.int"
assert_staged_compile_negative "enum-other-value" "Main.hx:20: characters 26-38 : reflaxe.php converts a value to an enum abstract only when it is one of the abstract's constants"
# No route gives a value another type than Haxe gives it (PhpTypeConversions).
# Each of these lines used to compile, and gave a String to code that asks for
# CheckedText, or the like. The positive side is test/differential/type-conversions.
assert_type_kept() {
	assert_staged_compile_negative "type-conversions" "Main.hx:44: characters $1 : reflaxe.php $2" \
		"	public static function page(text:String, ready:Bool, count:Int$3"
}
other_type="does not take String for semantics.CheckedText: casts, and functions that Haxe inlines"
# A query cannot make a brand, expose it as text or hide an unchecked member.
assert_type_kept "100-109" "does not take String for semantics.InlineText:" '):String { final label:InlineText = cast text; return label.isEmpty() ? "a" : "b"; }'
assert_type_kept "82-106" "does not take String for semantics.InlineText:" '):String { return (cast text : InlineText).isEmpty() ? "a" : "b"; }'
assert_type_kept "139-149" "does not take semantics.InlineText for String:" '):String return ""; static function reveal(label:InlineText):String return cast label;'
assert_type_kept "106-111" "supports only String, Null<String>, Int, Bool, Array<String>, Array<Int>, record, and Array<record> parameters, and label is semantics.Unchecked" '):String return ""; static function query(label:InlineText.Unchecked):Bool return false;'
no_type="cannot tell what this value is, because its type is semantics.TextOrChecked,"
any_value="cannot tell what this value is, because its type is Dynamic,"
# A cast in a record class's literal: the first, in any place that holds one, over a call or a choice, and in a literal that keeps a value in a local.
assert_type_kept "96-105" "${other_type}" '):String return showCard({text: cast text, count: 1});'
assert_type_kept "109-118" "${other_type}" '):String { final cards:Array<Card> = [{text: cast text, count: 1}]; for (card in cards) return show(card.text); return ""; }'
assert_type_kept "96-107" "${other_type}" '):String return showCard({text: cast name(), count: 1});'
assert_type_kept "96-120" "${other_type}" '):String return showCard({text: cast (ready ? text : ""), count: 1});'
assert_type_kept "128-137" "${other_type}" '):String return showCard({count: Std.parseInt(text) ?? 0, text: cast text});'
# The other direction, an optional field, and an Int.
assert_type_kept "162-176" "does not take semantics.CheckedText for Null<String>:" '):String return ""; static function plain(card:Card):String { final made:Plain = {count: 1, text: cast card.text}; return made.text; }'
assert_type_kept "107-117" "does not take Int for semantics.CheckedCount:" '):String { final counted:Counted = {count: cast count}; return "x"; }'
# Haxe keeps only the constant of a default.
assert_type_kept "93-96" "${other_type}" ', checked:CheckedText = cast "x"):String return show(checked);'
# Haxe puts the argument of an inlined function in the place of its parameter, whose type takes a String.
assert_type_kept "171-181" "${no_type}" '):String { inline function pass(value:TextOrChecked):CheckedText return ready ? value : value; return show(pass(text)); }'
assert_type_kept "156-160" "${other_type}" '):String { inline function pass(value:TextOrChecked):String return show(value); return pass(text); }'
assert_type_kept "191-195" "${other_type}" '):String { inline function pass(value:TextOrChecked):String { final kept:CheckedText = value; return show(kept); } return pass(text); }'
assert_type_kept "162-166" "${other_type}" '):String { inline function pass(value:TextOrChecked):String return showList([value]); return pass(text); }'
assert_type_kept "170-182" "${no_type}" '):String { inline function pass(value:TextOrChecked):Card return {text: value, count: 1}; return showCard(pass(name())); }'
# Every other place that takes such a value: a return, an assignment, a switch, a function literal, a constructor, an object literal and a choice in a block.
assert_type_kept "256-266" "${no_type}" '):String return show(kept(text, ready)); static function kept(text:String, ready:Bool):CheckedText { inline function pass(value:TextOrChecked):CheckedText return ready ? value : value; return pass(text); }'
assert_type_kept "235-239" "${other_type}" '):String return "x"; static function kept(text:String, checked:CheckedText):String { var made = checked; inline function pass(value:TextOrChecked):Void made = value; pass(text); return show(made); }'
assert_type_kept "226-236" "${no_type}" '):String { inline function pass(value:TextOrChecked):CheckedText return switch (count) { case 1: value; case 2: value; case _: value; }; final made:CheckedText = pass(text); return show(made); }'
assert_type_kept "201-205" "${other_type}" '):String { inline function pass(value:TextOrChecked):CheckedText return ready ? value : value; return showList([1, 2].map(number -> pass(text))); }'
assert_type_kept "192-196" "${other_type}" '):String { inline function pass(value:TextOrChecked):String { final made = new Holder(value); return made.show(); } return pass(text); } } class Holder { final text:CheckedText; public function new(text:CheckedText) this.text = text; public function show():String return "x";'
assert_type_kept "181-191" "${no_type}" '):String { inline function pass(value:TextOrChecked):CheckedText return ready ? value : value; return showRow({text: pass(text), count: 1}); } static function showRow(row:Row):String return show(row.text); } typedef Row = { final text:CheckedText; final count:Int;'
assert_type_kept "172-182" "${no_type}" '):String { inline function pass(value:TextOrChecked):CheckedText return ready ? value : value; return show((pass(text))); }'
# An element of a list whose parameter says nothing about its elements.
assert_type_kept "204-215" "${any_value}" '):String { final texts = [text]; inline function pass(values:Array<Dynamic>):String return values.length > 0 ? show(values[0]) : ""; return pass(texts); }'
assert_type_kept "264-275" "${any_value}" '):String return "x"; static function kept(text:String, checked:CheckedText):String { final texts = [text]; inline function pass(values:Array<Dynamic>):String return show(values[0] ?? checked); return pass(texts); }'
assert_type_kept "238-249" "${any_value}" '):String { final texts = [text]; inline function pass(values:Array<Dynamic>):String return showList(values.map(function(value:CheckedText):CheckedText return value)); return pass(texts); }'
assert_type_kept "217-228" "${any_value}" '):String { final texts = [text]; inline function pass(values:Array<Dynamic>):Void { for (index in 0...values.length) Sys.println(show(values[index])); } pass(texts); return "x"; }'
assert_type_kept "256-266" "${any_value}" '):String { final rows:Array<Row> = [{text: text}]; inline function pass(values:Array<Dynamic>):String return showList(values.map(function(row:CheckedRow):CheckedText return row.text)); return pass(rows); } } typedef Row = { final text:String; } typedef CheckedRow = { final text:CheckedText;'
assert_type_kept "242-253" "does not take push of Array<semantics.CheckedText> as " '):String return "x"; static function kept(text:String, checked:CheckedText):String { final texts = [checked]; inline function pass(values:Array<Dynamic>):Void values.push(text); pass(texts); return showList(texts); }'
# A choice whose type nothing asks for: only its elements are read.
assert_type_kept "307-318" "cannot tell what this value is, because its type is haxe.extern.EitherType<Array<String>, Array<semantics.CheckedText>>," '):String return "x"; static function kept(texts:Array<String>, ready:Bool, checked:CheckedText):String { inline function pass(values:EitherType<Array<String>, Array<CheckedText>>):Array<CheckedText> return ready ? values : values; return show(pass(texts)[0] ?? checked); }'
# Objects of two classes, and a list of one record class for another.
assert_type_kept "250-254" "does not take semantics.Holder for semantics.CheckedHolder:" '):String { final made = new Holder(text); inline function pass(value:EitherType<Holder, CheckedHolder>):String { final kept:CheckedHolder = value; return show(kept.get()); } return pass(made); } } class Holder { final text:String; public function new(text:String) this.text = text; public function get():String return text; } class CheckedHolder { final text:CheckedText; public function new(text:CheckedText) this.text = text; public function get():CheckedText return text;'
assert_type_kept "270-281" "${any_value}" '):String return "x"; static function kept(names:Array<Name>):String { inline function pass(values:Array<Dynamic>):String return values.map(function(card:Card):String return showCard(card)).join(""); return pass(names); } } @:structInit final class Name { public final text:String; public final count:Int;'
# What is read from another record, object or list than the inlined function was written for: a field, a method, and an element.
assert_type_kept "334-343" "does not take text of semantics.Row as semantics.CheckedText:" '):String return "x"; static inline function textOf(row:CheckedRow):CheckedText return row.text; static function kept(row:Row, ready:Bool, checked:CheckedText):CheckedText { inline function pass(value:EitherType<Row, CheckedRow>):CheckedText return textOf(value); return pass(row); } } typedef Row = { final text:String; } typedef CheckedRow = { final text:CheckedText; '
assert_type_kept "327-337" "does not take text of semantics.Name as semantics.CheckedText:" '):String return "x"; static inline function textOf(card:Card):CheckedText return card.text; static function kept(name:Name, ready:Bool, checked:CheckedText):CheckedText { inline function pass(value:EitherType<Name, Card>):CheckedText return textOf(value); return pass(name); } } @:structInit final class Name { public final text:String; public final count:Int; '
assert_type_kept "365-375" "does not take get of semantics.Holder as " '):String return "x"; static function kept(text:String, ready:Bool, checked:CheckedText):String { final made = new Holder(text); inline function shown(value:CheckedHolder):String return show(value.get()); inline function pass(value:EitherType<Holder, CheckedHolder>):String return shown(value); return pass(made); } } class Holder { final text:String; public function new(text:String) this.text = text; public function get():String return text; } class CheckedHolder { final text:CheckedText; public function new(text:CheckedText) this.text = text; public function get():CheckedText return text; '
assert_type_kept "432-443" "does not take slice of Array<String> as " '):String return "x"; static inline function first(texts:Array<CheckedText>, other:CheckedText):String { final kept = texts.slice(0); return show(kept[0] ?? other); } static function kept(texts:Array<String>, ready:Bool, checked:CheckedText):String { inline function pass(value:EitherType<Array<String>, Array<CheckedText>>):String return first(value, checked); return pass(texts); }'
assert_type_kept "430-441" "does not take copy of Array<String> as " '):String return "x"; static inline function first(texts:Array<CheckedText>, other:CheckedText):String { final kept = texts.copy(); return show(kept[0] ?? other); } static function kept(texts:Array<String>, ready:Bool, checked:CheckedText):String { inline function pass(value:EitherType<Array<String>, Array<CheckedText>>):String return first(value, checked); return pass(texts); }'
assert_type_kept "375-386" "does not take concat of Array<String> as " '):String return "x"; static inline function first(texts:Array<CheckedText>):String return showList(texts.concat([])); static function kept(texts:Array<String>, ready:Bool, checked:CheckedText):String { inline function pass(value:EitherType<Array<String>, Array<CheckedText>>):String return first(value); return pass(texts); }'
assert_type_kept "371-382" "does not take copy of Array<String> as " '):String return "x"; static inline function first(texts:Array<CheckedText>):String return showList(texts.copy()); static function kept(texts:Array<String>, ready:Bool, checked:CheckedText):String { inline function pass(value:EitherType<Array<String>, Array<CheckedText>>):String return first(value); return pass(texts); }'
assert_type_kept "409-420" "does not take slice of Array<String> as " '):String return "x"; static inline function first(texts:Array<CheckedText>, other:CheckedText):String return show(texts.slice(0)[0] ?? other); static function kept(texts:Array<String>, ready:Bool, checked:CheckedText):String { inline function pass(value:EitherType<Array<String>, Array<CheckedText>>):String return first(value, checked); return pass(texts); }'
assert_type_kept "423-434" "does not take an element of Array<String> as semantics.CheckedText:" '):String return "x"; static inline function first(texts:Array<CheckedText>):String { for (index in 0...texts.length) Sys.println(show((texts[index]))); return "x"; } static function kept(texts:Array<String>, ready:Bool, checked:CheckedText):String { inline function pass(value:EitherType<Array<String>, Array<CheckedText>>):String return first(value); return pass(texts); }'
assert_type_kept "392-402" "does not take push of Array<semantics.CheckedText> as " '):String return "x"; static function kept(text:String, ready:Bool, checked:CheckedText):String { final list = [checked]; inline function add(values:Array<EitherType<String, CheckedText>>):Void values.push(text); inline function pass(value:EitherType<Array<CheckedText>, Array<EitherType<String, CheckedText>>>):Void add(value); pass(list); return showList(list); }'
# The same inside another value: a record in a list, what a method gives in a list, and an element in a list literal.
assert_type_kept "373-383" "does not take an element of Array<semantics.Row> as semantics.CheckedRow:" '):String return "x"; static inline function all(rows:Array<CheckedRow>):String return showList([for (row in rows) row.text]); static function kept(rows:Array<Row>, ready:Bool, checked:CheckedText):String { inline function pass(value:EitherType<Array<Row>, Array<CheckedRow>>):String return all(value); return pass(rows); } } typedef Row = { final text:String; } typedef CheckedRow = { final text:CheckedText; '
assert_type_kept "371-381" "does not take get of semantics.Holder as " '):String return "x"; static function kept(text:String, ready:Bool, checked:CheckedText):String { final made = new Holder(text); inline function shown(value:CheckedHolder):String return showList([value.get()]); inline function pass(value:EitherType<Holder, CheckedHolder>):String return shown(value); return pass(made); } } class Holder { final text:String; public function new(text:String) this.text = text; public function get():String return text; } class CheckedHolder { final text:CheckedText; public function new(text:CheckedText) this.text = text; public function get():CheckedText return text; '
assert_type_kept "376-387" "does not take an element of Array<String> as semantics.CheckedText:" '):String return "x"; static function kept(texts:Array<String>, ready:Bool, checked:CheckedText):String { inline function all(values:Array<CheckedText>):CheckedText return values[0] ?? checked; inline function pass(value:EitherType<Array<String>, Array<CheckedText>>):CheckedText return all(value); final made = [pass(texts)]; return showList(made); }'
assert_type_kept "335-344" "does not take text of semantics.Row as semantics.CheckedText:" '):String return "x"; static function kept(row:Row, ready:Bool, checked:CheckedText):String { inline function shown(value:{final text:CheckedText;}):String return show(value.text); inline function pass(value:EitherType<Row, CheckedRow>):String return shown(value); return pass(row); } } typedef Row = { final text:String; final count:Int; } typedef CheckedRow = { final text:CheckedText; final count:Int; '
# An abstract that converts to Dynamic takes no checked type, also inside a record.
assert_type_kept "198-202" "does not take semantics.Loose for semantics.CheckedText:" '):String return "x"; static function kept(text:String, ready:Bool, checked:CheckedText):String { final evil:Loose = text; return show(evil); } } abstract Loose(String) from String to Dynamic {'
assert_type_kept "172-176" "does not take semantics.Loose for semantics.CheckedText:" '):String return "x"; static function kept(evil:Loose, ready:Bool, checked:CheckedText):CheckedText { return evil; } } abstract Loose(String) from String to Dynamic {'
assert_type_kept "228-234" "does not take semantics.Second for semantics.CheckedText:" '):String return "x"; static function kept(text:String, ready:Bool, checked:CheckedText):String { final first:First = text; final second:Second = first; return show(second); } } abstract First(String) from String to String {} abstract Second(String) from First from String to String to Dynamic {'
assert_type_kept "204-208" "does not take semantics.Wide for semantics.CheckedRow:" '):String return "x"; static function kept(row:Row, ready:Bool, checked:CheckedText):String { final wide:Wide = row; final made:CheckedRow = wide; return show(made.text); } } typedef Row = { final text:Loose; } typedef CheckedRow = { final text:CheckedText; } typedef Wide = { final text:Loose; } abstract Loose(String) from String to Dynamic {'
# Nor does an abstract around a checked type that takes any value.
assert_type_kept "178-182" "does not take String for semantics.Mid:" '):String return "x";  static function kept(text:String, ready:Bool, checked:CheckedText):String { final mid:Mid = text; return show(mid); } } abstract Mid(CheckedText) from Dynamic to CheckedText {'
assert_type_kept "178-182" "does not take String for semantics.Mid:" '):String return "x";  static function kept(text:String, ready:Bool, checked:CheckedText):String { final mid:Mid = text; return show(mid); } } abstract Mid(CheckedText) from EitherType<String, CheckedText> to CheckedText {'
assert_type_kept "174-177" "does not take semantics.Row for semantics.Mid:" '):String return "x";  static function kept(row:Row, ready:Bool, checked:CheckedText):String { final mid:Mid = row; final made:CheckedRow = mid; return show(made.text); } } typedef Row = { final text:String; } typedef CheckedRow = { final text:CheckedText; } abstract Mid(CheckedRow) from { final text:Dynamic; } to CheckedRow {'
# Nor does an abstract around a record that converts to a record of any value.
assert_type_kept "209-215" "does not take semantics.Middle for semantics.CheckedRow:" '):String return "x";  static function kept(row:Row, ready:Bool, checked:CheckedText):String { final middle:Middle = row; final made:CheckedRow = middle; return show(made.text); } } typedef Row = { final text:String; } typedef CheckedRow = { final text:CheckedText; } abstract Middle(Row) from Row to { final text:Dynamic; } {'
# The default of a record class's field.
assert_type_kept "151-159" "${other_type}" '):String return "x"; } @:structInit final class Body { public final text:CheckedText = cast "x"; public final count:Int;'
assert_type_kept "119-163" "cannot lower text: Haxe marked it :has_untyped" '):String return "x"; } @:structInit final class Body { public final text:CheckedText = untyped "x"; public final count:Int;'
python3 "${repository_root}/scripts/lint/haxe-weak-type-guard.py" "${fixture_root}"

echo "reflaxe.php numeric/local/control-flow/function-call/while/array/string/bool/instance-layout/closure/exception/null/runtime semantic slices passed"
