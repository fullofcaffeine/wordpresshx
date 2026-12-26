#!/usr/bin/env bash
set -euo pipefail

# Format the given Haxe files in place, and never leave a file that the
# formatter broke. The pre-commit hook calls this for the staged files.
#
# Haxe Formatter 1.18.0 takes some markup literals apart: `return <Select
# onChange={v -> go(v)} />;` becomes `return < Select ... / >;`, which Haxe
# cannot parse. So Haxe's own parser reads every file that the
# formatter changed. If the formatter brought in a parser error, the author's
# version comes back, and the command fails and says what to write.

if [[ "$#" -eq 0 ]]; then
  echo "[format-haxe] ERROR: give at least one Haxe file." >&2
  exit 2
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-format-haxe.XXXXXX")"
trap 'rm -rf "${work}"' EXIT

# Print the first parser error of a Haxe file, or nothing. Diagnostics of kind 4
# are parser errors. The others, such as an import that is not found without
# the project's libraries, do not count. Another answer than a list of
# diagnostics is a failure, never a pass. The check has no target, and there Haxe
# answers an import such as js.lib.Error with one error in place of the list, so
# the packages of single targets are allowed.
parser_error() {
  local answer package
  local allowed=()
  for package in js php eval; do
    allowed+=(--macro "allowPackage(\"${package}\")")
  done
  answer="$(haxe -cp "$(dirname "$1")" "${allowed[@]}" --display "$1@0@diagnostics" 2>&1)" || true
  python3 - "$1" "${answer}" <<'PY'
import json
import pathlib
import sys

path, answer = sys.argv[1:]
try:
    entries = json.loads(answer)
    errors = [item for entry in entries for item in entry["diagnostics"] if item["kind"] == 4]
except (ValueError, KeyError, TypeError):
    sys.exit(f"[format-haxe] ERROR: Haxe did not check {path}: {answer[:400]}")
if errors:
    line = errors[0]["range"]["start"]["line"]
    text = pathlib.Path(path).read_text(encoding="utf-8").splitlines()
    print(f"{errors[0]['args']}, at: {text[line].strip() if line < len(text) else 'the end of the file'}")
PY
}

format_args=()
index=0
for file in "$@"; do
  mkdir "${work}/${index}"
  cp -f -- "${file}" "${work}/${index}/"
  format_args+=("-s" "${file}")
  index=$((index + 1))
done
haxelib run formatter "${format_args[@]}"

broken=0
index=0
for file in "$@"; do
  original="${work}/${index}/$(basename "${file}")"
  index=$((index + 1))
  if cmp -s -- "${file}" "${original}"; then
    continue
  fi
  # A file that Haxe could not parse before, such as a test of a syntax error, is not the formatter's fault.
  if ! problem="$(parser_error "${file}")" || ! before="$(parser_error "${original}")"; then
    cp -f -- "${original}" "${file}"
    exit 1
  fi
  if [[ -n "${problem}" && -z "${before}" ]]; then
    cp -f -- "${original}" "${file}"
    echo "[format-haxe] ERROR: ${file} is as you wrote it, because the formatter would break its markup (${problem})." >&2
    broken=1
  fi
done
if [[ "${broken}" -ne 0 ]]; then
  cat >&2 <<'TEXT'
[format-haxe] Haxe Formatter 1.18.0 breaks a markup value that is one element ending in "/>", when a line break follows
[format-haxe] its name or when it holds a ">", as in an arrow function, and a value that is a fragment <>...</>. Write a
[format-haxe] closing tag, as in <Select ...></Select>, or put the markup in an element such as <div>. Then stage the file again.
TEXT
  exit 1
fi
