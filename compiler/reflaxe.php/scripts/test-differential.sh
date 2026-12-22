#!/usr/bin/env bash
# Run every program in test/differential/<name>/src (main class differential.Main)
# twice: on the Haxe interpreter, and as the PHP that reflaxe.php generates.
# Both runs must print the same output and agree on success or failure.
#
# The Haxe interpreter is the oracle. It is an independent implementation of
# Haxe semantics, so a difference is a reflaxe.php bug. Both builds keep Haxe
# from writing a short loop out pass by pass (loop_unroll_max_cost=0): for a
# loop over an array literal, that optimization evaluates the second element
# after the first pass, where the loop evaluates the whole literal first. To add a case, add a
# folder; keep each program inside the subset reflaxe.php admits today.
#
# A fixture may list source files (paths relative to src, one per line) in a
# crlf-sources file. The runner compiles a copy with those files rewritten to
# CRLF line endings, for files Haxe reads but reflaxe.php must not.
#
# A fixture that calls a typed native PHP function declares it twice, outside
# the source root: php-support/ holds the `@:phpGlobalFunction` extern the PHP
# build uses, and interp-support/ holds a Haxe model of the same function's
# documented behavior for the inputs the program uses, which the interpreter
# runs. The PHP build never sees the model and the interpreter never sees the
# extern.
#
# A fixture may keep library declarations in lib/, outside its source root,
# as a library on the class path would provide them (reflaxe.php compiles no
# class from there). Both runs get it.
#
# A fixture may list reflaxe.php defines (name=value, one per line) in a
# defines file, such as reflaxe_php_namespace. Only the PHP build gets them.
#
# A fixture with a dce-full file is also built with `-dce full`, which can
# remove members Haxe inlined everywhere, and that PHP must print the same.
#
# A fixture may keep generated PHP reviewed by hand in expected/, each file
# at the path of the generated file it must equal. Use it when the shape of
# the PHP matters beyond what the program prints, such as a PHPDoc type that
# static analysis reads.
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${package_root}"
temporary_root="$(mktemp -d "${TMPDIR:-/tmp}/reflaxe-php-differential.XXXXXX")"
trap 'rm -rf "${temporary_root}"' EXIT

fixture_count=0
failure_count=0
for fixture in test/differential/*/; do
  name="$(basename "${fixture}")"
  source_root="${fixture}src"
  if [[ -f "${fixture}crlf-sources" ]]; then
    crlf_root="${temporary_root}/${name}-src"
    cp -R "${source_root}" "${crlf_root}"
    while IFS= read -r relative || [[ -n "${relative}" ]]; do
      target="${crlf_root}/${relative}"
      if [[ ! -f "${target}" ]]; then
        echo "[differential] ERROR: ${name}/crlf-sources lists a missing file: ${relative}" >&2
        exit 1
      fi
      perl -pi -e 's/\n/\r\n/' "${target}"
      if ! grep -q $'\r' "${target}"; then
        echo "[differential] ERROR: ${name}/crlf-sources: ${relative} has no CRLF line endings after the rewrite" >&2
        exit 1
      fi
    done <"${fixture}crlf-sources"
    source_root="${crlf_root}"
  fi
  output="${temporary_root}/${name}"
  fixture_count=$((fixture_count + 1))
  php_support=()
  interp_support=()
  if [[ -d "${fixture}php-support" || -d "${fixture}interp-support" ]]; then
    if [[ ! -d "${fixture}php-support" || ! -d "${fixture}interp-support" ]]; then
      echo "[differential] ERROR: ${name} needs both php-support and interp-support" >&2
      exit 1
    fi
    php_support=(-cp "${fixture}php-support")
    interp_support=(-cp "${fixture}interp-support")
  fi

  library=()
  if [[ -d "${fixture}lib" ]]; then
    library=(-cp "${fixture}lib")
  fi

  php_defines=()
  if [[ -f "${fixture}defines" ]]; then
    while IFS= read -r define || [[ -n "${define}" ]]; do
      php_defines+=(-D "${define}")
    done <"${fixture}defines"
  fi

  haxe -cp src "${php_support[@]+"${php_support[@]}"}" "${library[@]+"${library[@]}"}" -cp "${source_root}" -lib reflaxe:4.0.0-beta -main differential.Main \
    "${php_defines[@]+"${php_defines[@]}"}" \
    -D "reflaxe_php_output=${output}" \
    -D reflaxe_php_profile=php74-modern-v1 \
    -D "reflaxe_php_source_root=${source_root}" \
    --macro 'reflaxe.php.compiler.CompilerInit.Start()'

  dce_problem=""
  if [[ -f "${fixture}dce-full" ]]; then
    if ! haxe -cp src "${php_support[@]+"${php_support[@]}"}" "${library[@]+"${library[@]}"}" -cp "${source_root}" -lib reflaxe:4.0.0-beta \
      -main differential.Main -dce full "${php_defines[@]+"${php_defines[@]}"}" \
      -D "reflaxe_php_output=${output}-dce" \
      -D reflaxe_php_profile=php74-modern-v1 \
      -D "reflaxe_php_source_root=${source_root}" \
      --macro 'reflaxe.php.compiler.CompilerInit.Start()' >"${output}.dce.build" 2>&1; then
      dce_problem="the -dce full build failed: $(<"${output}.dce.build")"
    fi
  fi

  set +e
  haxe "${interp_support[@]+"${interp_support[@]}"}" "${library[@]+"${library[@]}"}" -cp "${source_root}" -D loop_unroll_max_cost=0 --run differential.Main \
    >"${output}.haxe.out" 2>"${output}.haxe.err"
  haxe_status=$?
  php -d error_reporting=-1 -d display_errors=stderr "${output}/bootstrap.php" \
    >"${output}.php.out" 2>"${output}.php.err"
  php_status=$?
  set -e

  golden_problem=""
  if [[ -d "${fixture}expected" ]]; then
    while IFS= read -r golden; do
      relative="${golden#"${fixture}expected/"}"
      if ! cmp -s "${golden}" "${output}/${relative}"; then
        golden_problem="${relative} differs from its reviewed golden"
        /usr/bin/diff -u "${golden}" "${output}/${relative}" >&2 || true
      fi
    done < <(find "${fixture}expected" -type f | sort)
  fi

  if [[ -z "${dce_problem}" && -f "${fixture}dce-full" ]]; then
    php -d error_reporting=-1 -d display_errors=stderr "${output}-dce/bootstrap.php" >"${output}.dce.out" 2>&1 || true
    if ! cmp -s "${output}.haxe.out" "${output}.dce.out"; then
      dce_problem="the -dce full build prints other output than the Haxe interpreter"
    fi
  fi

  problem=""
  if [[ -n "${dce_problem}" ]]; then
    problem="${dce_problem}"
  elif [[ -n "${golden_problem}" ]]; then
    problem="${golden_problem}"
  elif ! cmp -s "${output}.haxe.out" "${output}.php.out"; then
    problem="output differs (left: Haxe interpreter, right: PHP)"
  elif (( (haxe_status == 0) != (php_status == 0) )); then
    problem="exit status differs: Haxe ${haxe_status}, PHP ${php_status}"
  elif (( php_status == 0 )) && [[ -s "${output}.php.err" ]]; then
    problem="PHP wrote warnings or notices"
  fi

  if [[ -n "${problem}" ]]; then
    failure_count=$((failure_count + 1))
    echo "[differential] FAIL ${name}: ${problem}" >&2
    /usr/bin/diff "${output}.haxe.out" "${output}.php.out" >&2 || true
    cat "${output}.php.err" >&2
  elif [[ -f "${fixture}defines" ]] && grep -q '^reflaxe_php_namespace=' "${fixture}defines" \
    && ! grep -q '^namespace ' "${output}/modules/12_differential/4_Main/4_Main.php"; then
    failure_count=$((failure_count + 1))
    echo "[differential] FAIL ${name}: reflaxe_php_namespace did not reach the generated classes" >&2
  else
    echo "[differential] ok   ${name}"
  fi
done

if (( fixture_count == 0 )); then
  echo "[differential] ERROR: no fixtures found under test/differential" >&2
  exit 1
fi
if (( failure_count > 0 )); then
  echo "[differential] ${failure_count} of ${fixture_count} programs differ between Haxe and PHP" >&2
  exit 1
fi
echo "[differential] ${fixture_count} programs print the same on Haxe and PHP"
