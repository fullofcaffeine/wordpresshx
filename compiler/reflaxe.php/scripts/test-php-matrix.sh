#!/usr/bin/env bash
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fixture="build/generic-printer-fixture.php"
correlation_fixture="build/source-correlation-fixture.php"
semantic_fixture="build/exact-php-semantic-matrix"
# The native Int argument differential (test/differential/native-int-arguments):
# the Haxe interpreter's output is the expectation on both PHP versions.
native_int_root="test/differential/native-int-arguments"
native_int_fixture="build/native-int-arguments"
# The list-of-records and enum-field differential (test/differential/record-lists),
# whose closed enum abstracts include one from outside the source root (lib/).
record_lists_root="test/differential/record-lists"
record_lists_fixture="build/record-lists"
# The everyday statements differential (test/differential/everyday-code).
everyday_root="test/differential/everyday-code"
everyday_fixture="build/everyday-code"
# The standard library differential (test/differential/standard-library): PHP 7.4 has no str_contains and sorts otherwise.
library_root="test/differential/standard-library"
library_fixture="build/standard-library"
expected_output='{"total":14,"count":4,"error":"RuntimeException","label":"generic"}'
semantic_expected_output="$(<"${package_root}/test/semantic-matrix/expected.stdout")"

if [[ ! -f "${package_root}/${fixture}" || ! -f "${package_root}/${correlation_fixture}" ]]; then
  echo "missing generated PHP fixture; run scripts/test.sh first" >&2
  exit 1
fi
rm -rf -- "${package_root}/${semantic_fixture}" "${package_root}/${native_int_fixture}" "${package_root}/${record_lists_fixture}" "${package_root}/${everyday_fixture}" "${package_root}/${library_fixture}"
(
  cd "${package_root}"
  haxe test/semantic-matrix/build.hxml -D "reflaxe_php_output=${semantic_fixture}"
  haxe -cp src -cp "${native_int_root}/php-support" -cp "${native_int_root}/src" -lib reflaxe:4.0.0-beta -main differential.Main \
    -D "reflaxe_php_output=${native_int_fixture}" \
    -D reflaxe_php_profile=php74-modern-v1 \
    -D "reflaxe_php_source_root=${native_int_root}/src" \
    --macro 'reflaxe.php.compiler.CompilerInit.Start()'
  haxe -cp src -cp "${record_lists_root}/lib" -cp "${record_lists_root}/src" -lib reflaxe:4.0.0-beta -main differential.Main \
    -D "reflaxe_php_output=${record_lists_fixture}" \
    -D reflaxe_php_profile=php74-modern-v1 \
    -D "reflaxe_php_source_root=${record_lists_root}/src" \
    --macro 'reflaxe.php.compiler.CompilerInit.Start()'
  haxe -cp src -cp "${everyday_root}/src" -lib reflaxe:4.0.0-beta -main differential.Main \
    -D "reflaxe_php_output=${everyday_fixture}" \
    -D reflaxe_php_profile=php74-modern-v1 \
    -D "reflaxe_php_source_root=${everyday_root}/src" \
    --macro 'reflaxe.php.compiler.CompilerInit.Start()'
  haxe -cp src -cp "${library_root}/src" -lib reflaxe:4.0.0-beta -main differential.Main \
    -D "reflaxe_php_output=${library_fixture}" \
    -D reflaxe_php_profile=php74-modern-v1 \
    -D "reflaxe_php_source_root=${library_root}/src" \
    --macro 'reflaxe.php.compiler.CompilerInit.Start()'
)
record_lists_expected="$(cd "${package_root}" && haxe -cp "${record_lists_root}/lib" -cp "${record_lists_root}/src" --run differential.Main)"
everyday_expected="$(cd "${package_root}" && haxe -cp "${everyday_root}/src" -D loop_unroll_max_cost=0 --run differential.Main)"
library_expected="$(cd "${package_root}" && haxe -cp "${library_root}/src" -D loop_unroll_max_cost=0 --run differential.Main)"
native_int_expected="$(cd "${package_root}" && haxe -cp "${native_int_root}/interp-support" -cp "${native_int_root}/src" --run differential.Main)"

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker is required for the exact PHP runtime matrix" >&2
  exit 1
fi
docker info >/dev/null

php74_image="docker.io/library/php@sha256:620a6b9f4d4feef2210026172570465e9d0c1de79766418d3affd09190a7fda5"
php84_image="docker.io/library/php@sha256:6d4c0213d8e0ef5bfdbd1fb355ae33a36c203b0ea91c9996c15db11def0f1367"

run_fixture() {
  local label="$1"
  local expected_version="$2"
  local image="$3"
  local version
  local output

  version="$(docker run --rm --network none "${image}" php -r 'echo PHP_VERSION;')"
  if [[ "${version}" != "${expected_version}" ]]; then
    echo "${label} version mismatch: expected ${expected_version}, found ${version}" >&2
    exit 1
  fi

  docker run --rm --network none --mount "type=bind,src=${package_root},dst=/work,readonly" -w /work "${image}" php -l "${fixture}"
	docker run --rm --network none --mount "type=bind,src=${package_root},dst=/work,readonly" -w /work "${image}" php -l "${correlation_fixture}"
  docker run --rm --network none --mount "type=bind,src=${package_root},dst=/work,readonly" -w /work "${image}" sh -euc \
    "find '${semantic_fixture}' -type f -name '*.php' -print0 | sort -z | xargs -0 -n 1 php -l"
  output="$(docker run --rm --network none --mount "type=bind,src=${package_root},dst=/work,readonly" -w /work "${image}" php "${fixture}")"
  if [[ "${output}" != "${expected_output}" ]]; then
    echo "${label} runtime mismatch: ${output}" >&2
    exit 1
  fi
	set +e
	output="$(docker run --rm --network none --mount "type=bind,src=${package_root},dst=/work,readonly" -w /work "${image}" php "${correlation_fixture}" 2>&1)"
	local correlation_status=$?
	set -e
	if (( correlation_status == 0 )) || [[ "${output}" != *"RuntimeException: mapped café failure: generic"* ]]; then
		echo "${label} exact source-correlation failure fixture differed" >&2
		printf '%s\n' "${output}" >&2
		exit 1
	fi
  output="$(docker run --rm --network none \
    --mount "type=bind,src=${package_root},dst=/work,readonly" \
    -w /work "${image}" php -d error_reporting=-1 -d display_errors=stderr \
    "${semantic_fixture}/bootstrap.php" 2>&1)"
  if [[ "${output}" != "${semantic_expected_output}" ]]; then
    echo "${label} per-module semantic runtime mismatch or emitted stderr: ${output}" >&2
    exit 1
  fi
  output="$(docker run --rm --network none \
    --mount "type=bind,src=${package_root},dst=/work,readonly" \
    -w /work "${image}" php -d error_reporting=-1 -d display_errors=stderr \
    "${native_int_fixture}/bootstrap.php" 2>&1)"
  if [[ "${output}" != "${native_int_expected}" ]]; then
    echo "${label} native Int argument differential differs from the Haxe interpreter: ${output}" >&2
    exit 1
  fi
  output="$(docker run --rm --network none \
    --mount "type=bind,src=${package_root},dst=/work,readonly" \
    -w /work "${image}" php -d error_reporting=-1 -d display_errors=stderr \
    "${record_lists_fixture}/bootstrap.php" 2>&1)"
  if [[ "${output}" != "${record_lists_expected}" ]]; then
    echo "${label} list-of-records differential differs from the Haxe interpreter: ${output}" >&2
    exit 1
  fi
  output="$(docker run --rm --network none \
    --mount "type=bind,src=${package_root},dst=/work,readonly" \
    -w /work "${image}" php -d error_reporting=-1 -d display_errors=stderr \
    "${everyday_fixture}/bootstrap.php" 2>&1)"
  if [[ "${output}" != "${everyday_expected}" ]]; then
    echo "${label} everyday-code differential differs from the Haxe interpreter: ${output}" >&2
    exit 1
  fi
  output="$(docker run --rm --network none \
    --mount "type=bind,src=${package_root},dst=/work,readonly" \
    -w /work "${image}" php -d error_reporting=-1 -d display_errors=stderr \
    "${library_fixture}/bootstrap.php" 2>&1)"
  if [[ "${output}" != "${library_expected}" ]]; then
    echo "${label} standard-library differential differs from the Haxe interpreter: ${output}" >&2
    exit 1
  fi
  echo "${label} ${version} lint/runtime fixture passed"
}

run_fixture "php74" "7.4.33" "${php74_image}"
run_fixture "php84" "8.4.7" "${php84_image}"
