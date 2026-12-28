#!/usr/bin/env bash
# A warm `haxe --wait` compile server must produce exactly what a cold build
# produces: on repeated requests with no edit, and after an edit.
#
# Haxe caches the typed trees of unchanged modules, and those trees have already
# been through Haxe's filters. Before reflaxe.php re-typed its own sources on
# every request, the second identical request failed with a false error, and
# even when it passed, its PHP differed from a cold build (constant folding).
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "${package_root}"
temporary_root="$(mktemp -d "${TMPDIR:-/tmp}/reflaxe-php-warm.XXXXXX")"
server_pid=""
cleanup() {
  if [[ -n "${server_pid}" ]]; then
    kill "${server_pid}" 2>/dev/null || true
    wait "${server_pid}" 2>/dev/null || true
  fi
  rm -rf "${temporary_root}"
}
trap cleanup EXIT

source_root="${temporary_root}/src"
cp -R test/semantic-matrix/src "${source_root}"

build_arguments() {
  printf '%s\n' -cp src -cp "${source_root}" -lib reflaxe:4.0.0-beta -main semantics.Main \
    -D reflaxe_php_profile=php74-modern-v1 -D "reflaxe_php_source_root=${source_root}" \
    -D "reflaxe_php_output=$1" --macro 'reflaxe.php.compiler.CompilerInit.Start()'
}

cold_build() {
  rm -rf "$1"
  local arguments=()
  while IFS= read -r argument; do arguments+=("${argument}"); done < <(build_arguments "$1")
  haxe "${arguments[@]}"
}

warm_build() {
  local arguments=()
  while IFS= read -r argument; do arguments+=("${argument}"); done < <(build_arguments "$1")
  haxe --connect "${port}" "${arguments[@]}"
}

require_same() {
  if ! /usr/bin/diff -r "$1" "$2" >"${temporary_root}/diff.txt"; then
    head -40 "${temporary_root}/diff.txt" >&2
    echo "[warm-server] FAIL: $3" >&2
    exit 1
  fi
}

port="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1]); s.close()')"
haxe --wait "${port}" >"${temporary_root}/server.log" 2>&1 &
server_pid=$!
for _ in $(seq 1 50); do
  if haxe --connect "${port}" --version >/dev/null 2>&1; then
    break
  fi
  sleep 0.1
done

cold_build "${temporary_root}/cold"
for request in 1 2 3; do
  warm_build "${temporary_root}/warm"
  require_same "${temporary_root}/cold" "${temporary_root}/warm" "warm request ${request} differs from a cold build"
done

# Edit a source file between requests; the warm result must match a cold build
# of the edited source.
python3 - "${source_root}/semantics/Main.hx" <<'PY'
import sys
from pathlib import Path
path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
before = 'Sys.println("numeric-control-flow:pass");'
assert text.count(before) == 1, "edit anchor is missing from the semantic-matrix fixture"
path.write_text(text.replace(before, 'Sys.println("numeric-control-flow:pass (edited)");'), encoding="utf-8")
PY
cold_build "${temporary_root}/cold-edited"
warm_build "${temporary_root}/warm"
require_same "${temporary_root}/cold-edited" "${temporary_root}/warm" "warm request after an edit differs from a cold build"
# A stale class can still run. Verify that the rebuilt entry point executes
# the edited program, independently of how the PHP compiler lowers it.
haxe -cp "${source_root}" -main semantics.Main --interp > "${temporary_root}/expected"
php "${temporary_root}/warm/bootstrap.php" > "${temporary_root}/actual"
cmp "${temporary_root}/expected" "${temporary_root}/actual"

# A library enum abstract outside the source root: the server keeps its
# module's filtered tree between requests, and its constants must read the
# same on every request (test/differential/record-lists/lib).
lists_fixture="test/differential/record-lists"
lists_arguments() {
  printf '%s\n' -cp src -cp "${lists_fixture}/lib" -cp "${lists_fixture}/src" -lib reflaxe:4.0.0-beta -main differential.Main \
    -D reflaxe_php_profile=php74-modern-v1 -D "reflaxe_php_source_root=${lists_fixture}/src" \
    -D "reflaxe_php_output=$1" --macro 'reflaxe.php.compiler.CompilerInit.Start()'
}
rm -rf "${temporary_root}/lists-cold"
lists_cold=()
while IFS= read -r argument; do lists_cold+=("${argument}"); done < <(lists_arguments "${temporary_root}/lists-cold")
haxe "${lists_cold[@]}"
for request in 1 2 3; do
  lists_warm=()
  while IFS= read -r argument; do lists_warm+=("${argument}"); done < <(lists_arguments "${temporary_root}/lists-warm")
  haxe --connect "${port}" "${lists_warm[@]}"
  require_same "${temporary_root}/lists-cold" "${temporary_root}/lists-warm" "warm request ${request} of record-lists differs from a cold build"
done

echo "[warm-server] 3 repeated requests and 1 edit match cold builds, and 3 requests of a program with a library enum abstract"

# The first pass types Counter, the next adds Labels. The library must
# contain both, exactly as if Labels was part of the original request.
passes=(-cp src -cp test/typing-passes -cp test/library/src -lib reflaxe:4.0.0-beta -D reflaxe_php_profile=php74-modern-v1
  --macro 'reflaxe.php.compiler.CompilerInit.Start()')
library=("${passes[@]}" -D reflaxe_php_library -D reflaxe_php_source_root=test/library/src)
haxe "${library[@]}" library.Labels -D "reflaxe_php_output=${temporary_root}/all"
for mode in cold warm; do
  connection=()
  if [[ "$mode" == warm ]]; then connection=(--connect "${port}"); fi
  haxe "${connection[@]}" "${library[@]}" library.Counter --macro 'TypingPasses.loadLater()' -D "reflaxe_php_output=${temporary_root}/late"
  require_same "${temporary_root}/all" "${temporary_root}/late" "late typing lost part of a $mode library"
done

# Later types outside the application must not displace the entry point.
cycles=test/differential/class-cycles/src
program=("${passes[@]}" -cp "${cycles}" -main differential.Main -D "reflaxe_php_source_root=${cycles}")
haxe -cp "${cycles}" -main differential.Main --interp > "${temporary_root}/cycles-expected"
haxe --connect "${port}" "${program[@]}" --macro 'TypingPasses.loadLater()' -D "reflaxe_php_output=${temporary_root}/program"
php "${temporary_root}/program/bootstrap.php" > "${temporary_root}/cycles-actual"
cmp "${temporary_root}/cycles-expected" "${temporary_root}/cycles-actual"

# A duplicate in this request is an error even when both copies agree.
if haxe "${program[@]}" --macro 'TypingPasses.repeat()' -D "reflaxe_php_output=${temporary_root}/duplicate" > "${temporary_root}/duplicate.log" 2>&1; then
  echo "duplicate type in a single build passed" >&2
  exit 1
fi
grep -Fq "reflaxe.php received a duplicate module/type identity" "${temporary_root}/duplicate.log" || { cat "${temporary_root}/duplicate.log" >&2; exit 1; }
test ! -e "${temporary_root}/duplicate/bootstrap.php"
echo "[warm-server] multiple typing passes preserve libraries and the entry point, duplicate rejected"
