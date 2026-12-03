#!/usr/bin/env bash
# A library build (-D reflaxe_php_library) in a PHP namespace
# (-D reflaxe_php_namespace).
#
# The fixture in test/library has no main class, so its builds have no
# bootstrap file. Two builds of it, in the namespaces Acme\First and
# Acme\Second, loaded from their manifests' loadOrder into one PHP process,
# must not collide, including the compiler's runtime helper classes, and a
# PHP caller must get the hand-written expected.stdout. Two
# builds without a namespace collide, which shows what the namespace
# prevents. The generated class is compared with a golden reviewed by hand,
# two builds must be byte-identical, and wrong inputs fail before output.
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture_root="${package_root}/test/library"
temporary_root="$(mktemp -d "${TMPDIR:-/tmp}/reflaxe-php-library.XXXXXX")"
trap 'rm -rf -- "${temporary_root}"' EXIT

# compile_library <output> <source root> [extra Haxe arguments...]
compile_library() {
	local output_root="$1"
	local source_root="$2"
	shift 2
	(
		cd "${package_root}"
		haxe -cp src -cp "${source_root}" -lib reflaxe:4.0.0-beta \
			-D "reflaxe_php_output=${output_root}" \
			-D reflaxe_php_profile=php74-modern-v1 \
			-D "reflaxe_php_source_root=${source_root}" \
			"$@" \
			--macro 'reflaxe.php.compiler.CompilerInit.Start()'
	)
}

first="${temporary_root}/first"
first_again="${temporary_root}/first-again"
second="${temporary_root}/second"
for output_root in "${first}" "${first_again}"; do
	compile_library "${output_root}" "${fixture_root}/src" \
		-D reflaxe_php_library -D 'reflaxe_php_namespace=Acme\First' library.Labels
done
diff -ru "${first}" "${first_again}"
compile_library "${second}" "${fixture_root}/src" \
	-D reflaxe_php_library -D 'reflaxe_php_namespace=Acme\Second' library.Labels

cmp "${fixture_root}/expected/Labels.php" "${first}/modules/7_library/6_Labels/6_Labels.php"
while IFS= read -r generated_php; do
	php -l "${generated_php}" >/dev/null
done < <(find "${first}" "${second}" -type f -name '*.php' | sort)

test ! -e "${first}/bootstrap.php"
python3 - "${first}/reflaxe.php-artifacts.json" <<'PY'
import json
import sys

manifest = json.load(open(sys.argv[1], encoding="utf-8"))
if manifest["entrypoint"] is not None:
    raise SystemExit(f"a library build has no entry point: {manifest['entrypoint']!r}")
if manifest["namespace"] != "Acme\\First":
    raise SystemExit(f"manifest namespace differs: {manifest.get('namespace')!r}")
expected_order = [
    "modules/7_library/7_Counter/7_Counter.php",
    "modules/7_library/6_Labels/6_Labels.php",
    "runtime/ReflaxePhpInt32Runtime.php",
    "runtime/ReflaxePhpStringRuntime.php",
]
if sorted(manifest["loadOrder"]) != sorted(expected_order):
    raise SystemExit(f"library load order differs: {manifest['loadOrder']!r}")
if manifest["loadOrder"].index(expected_order[0]) > manifest["loadOrder"].index(expected_order[1]):
    raise SystemExit("Counter must load before the Labels class that calls it")
PY
grep -qx 'namespace Acme\\Second;' "${second}/runtime/ReflaxePhpInt32Runtime.php"

php -d error_reporting=-1 -d display_errors=1 "${fixture_root}/consumer.php" "${first}" "${second}" \
	>"${temporary_root}/actual.stdout" 2>"${temporary_root}/actual.stderr"
test ! -s "${temporary_root}/actual.stderr"
cmp "${fixture_root}/expected.stdout" "${temporary_root}/actual.stdout"

# Without a namespace, two builds declare the same global classes.
global_a="${temporary_root}/global-a"
global_b="${temporary_root}/global-b"
compile_library "${global_a}" "${fixture_root}/src" -D reflaxe_php_library library.Labels
compile_library "${global_b}" "${fixture_root}/src" -D reflaxe_php_library library.Labels
set +e
collision="$(php -d display_errors=1 -r '
	foreach (array_slice($argv, 1) as $root) {
		$manifest = json_decode((string) file_get_contents($root . "/reflaxe.php-artifacts.json"), true);
		foreach ($manifest["loadOrder"] as $path) {
			require_once $root . "/" . $path;
		}
	}' "${global_a}" "${global_b}" 2>&1)"
collision_status=$?
set -e
# The runtime helper loads first. PHP 7.4 says "Cannot declare class X,
# because the name is already in use"; PHP 8 says "Cannot redeclare class X".
if ((collision_status == 0)) || [[ "${collision}" != *"declare class ReflaxePhpInt32Runtime"* ]]; then
	printf '%s\n' "${collision}" >&2
	echo "two builds without a namespace did not collide as expected" >&2
	exit 1
fi

# expect_failure <name> <expected diagnostic> [extra Haxe arguments...]
expect_failure() {
	local name="$1"
	local expected="$2"
	shift 2
	local output_root="${temporary_root}/negative-${name}"
	local diagnostic
	local exit_code
	set +e
	diagnostic="$(compile_library "${output_root}" "$@" 2>&1)"
	exit_code=$?
	set -e
	if ((exit_code == 0)) || [[ "${diagnostic}" != *"${expected}"* ]]; then
		printf '%s\n' "${diagnostic}" >&2
		echo "library negative did not fail as expected: ${name}" >&2
		exit 1
	fi
	if [[ -d "${output_root}" ]] && find "${output_root}" -type f -print -quit | grep -q .; then
		echo "library negative wrote partial output: ${name}" >&2
		exit 1
	fi
}

expect_failure with-main "reflaxe.php library build (-D reflaxe_php_library) takes no -main class" \
	"${fixture_root}/negative/with-main" -D reflaxe_php_library -main library.Main
expect_failure no-main-without-library "reflaxe.php requires a Haxe-selected static main class" \
	"${fixture_root}/src" library.Labels
expect_failure absolute-namespace "reflaxe.php requires -D reflaxe_php_namespace=<relative PHP namespace" \
	"${fixture_root}/src" -D reflaxe_php_library -D 'reflaxe_php_namespace=\Acme\First' library.Labels
expect_failure invalid-namespace "reflaxe.php requires -D reflaxe_php_namespace=<relative PHP namespace" \
	"${fixture_root}/src" -D reflaxe_php_library -D 'reflaxe_php_namespace=Acme\Not-Valid' library.Labels

# PHP 7.4 reads these as keywords in a namespace name, in any letter case.
expect_failure reserved-namespace "reflaxe.php -D reflaxe_php_namespace segment \`List\` is a PHP reserved word" \
	"${fixture_root}/src" -D reflaxe_php_library -D 'reflaxe_php_namespace=Acme\List' library.Labels
expect_failure reserved-namespace-case "reflaxe.php -D reflaxe_php_namespace segment \`CLASS\` is a PHP reserved word" \
	"${fixture_root}/src" -D reflaxe_php_library -D 'reflaxe_php_namespace=CLASS\Labels' library.Labels

echo "reflaxe.php namespaced library builds passed"
