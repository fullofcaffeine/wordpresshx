#!/usr/bin/env bash
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"
readonly formatter_version="1.18.0"
mode="check"

case "${1:-}" in
  "") ;;
  --write) mode="write" ;;
  --tool-only) mode="tool-only" ;;
  *)
    echo "[guard:hx-format] ERROR: expected --write or --tool-only" >&2
    exit 2
    ;;
esac

if ! command -v haxelib >/dev/null 2>&1; then
  echo "[guard:hx-format] ERROR: haxelib is required." >&2
  exit 1
fi

formatter_help="$(haxelib run formatter --help 2>&1 || true)"
reported_version="$(printf '%s\n' "${formatter_help}" | awk '/^Haxe Formatter / {print $3; exit}')"
if [[ "${reported_version}" != "${formatter_version}" ]]; then
  echo "[guard:hx-format] ERROR: expected formatter ${formatter_version}, found ${reported_version:-none}." >&2
  echo "[guard:hx-format] Install: haxelib install formatter ${formatter_version}" >&2
  exit 1
fi

if [[ "${mode}" == "tool-only" ]]; then
  echo "[guard:hx-format] Formatter ${formatter_version} available."
  exit 0
fi

# Give the formatter files, not folders. It follows symbolic links when it
# walks a folder, and after a local CLI build packages/cli/build/browser-sdk
# links back to this checkout, so a walk of packages/ never ends. The files are
# the Haxe files git tracks or would track: untracked files are included, files
# that .gitignore covers (build output) are not, and a tracked file deleted from
# the working tree is skipped. The listing goes through a file so that a git
# failure stops the guard instead of leaving it with nothing to check.
listing="$(mktemp "${TMPDIR:-/tmp}/wordpresshx-hx-format.XXXXXX")"
trap 'rm -f "${listing}"' EXIT
git -C "${repository_root}" ls-files -z --cached --others --exclude-standard --deduplicate -- \
  'compiler/*.hx' 'packages/*.hx' 'profiles/*.hx' 'examples/*.hx' 'fixtures/*.hx' 'test/*.hx' 'tools/*.hx' \
  >"${listing}"
sources=()
while IFS= read -r -d '' source_file; do
  if [[ -f "${repository_root}/${source_file}" ]]; then
    sources+=("${repository_root}/${source_file}")
  fi
done <"${listing}"

if [[ "${#sources[@]}" -eq 0 ]]; then
  echo "[guard:hx-format] OK: no repository-owned Haxe sources found."
  exit 0
fi

if [[ "${mode}" == "write" ]]; then
  echo "[guard:hx-format] Formatting repository-owned Haxe with formatter ${formatter_version}..."
else
  echo "[guard:hx-format] Checking repository-owned Haxe with formatter ${formatter_version}..."
fi

# Haxelib starts the formatter through one shell command line, and Linux
# limits one argument to 128 KiB (MAX_ARG_STRLEN): a longer list fails with
# status 127 and no message. Give the formatter the files in batches of at most
# 96 KiB of paths, which leaves room for quoting.
readonly batch_limit=98304
status=0
batch=()
batch_bytes=0
run_batch() {
  if [[ "${#batch[@]}" -eq 0 ]]; then
    return
  fi
  if [[ "${mode}" == "write" ]]; then
    haxelib run formatter "${batch[@]}" || status=1
  else
    haxelib run formatter "${batch[@]}" --check || status=1
  fi
  batch=()
  batch_bytes=0
}
# The length of a path in bytes, not characters.
byte_length() {
  local LC_ALL=C
  path_bytes=${#1}
}
for source_file in "${sources[@]}"; do
  byte_length "${source_file}"
  size=$((path_bytes + 8))
  if ((batch_bytes + size > batch_limit)); then
    run_batch
  fi
  batch+=("-s" "${source_file}")
  batch_bytes=$((batch_bytes + size))
done
run_batch

if [[ "${status}" -ne 0 ]]; then
  echo "[guard:hx-format] ERROR: the formatter reported the files above." >&2
  exit 1
fi
echo "[guard:hx-format] OK"
