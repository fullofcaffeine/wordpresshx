#!/usr/bin/env bash
set -euo pipefail

# Generate packages/cli/project-api/wordpresshx/CoreHooks.hx, the typed
# contracts of WordPress 7.0 core hooks, from the WordPress source in the
# repository's pinned WordPress 7.0 image:
#
#   bash scripts/wordpress-hooks/generate.sh           write the file
#   bash scripts/wordpress-hooks/generate.sh --check   fail when it differs
#
# scripts/wordpress/verify-distribution.py first proves that the image's
# /usr/src/wordpress is the official WordPress 7.0 release tree locked in
# profiles/wp70-release/source.lock.json. extract-core-hooks.php then reads
# that tree with the image's own PHP, without network, and applies
# overrides.json. Haxe Formatter 1.18.0, the version the format guard uses,
# formats the result. The same image, override list and generator give the
# same bytes, so --check proves that the committed file is their output.

mode="write"
case "${1:-}" in
  "") ;;
  --check) mode="check" ;;
  *)
    echo "usage: generate.sh [--check]" >&2
    exit 2
    ;;
esac

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
generator_root="${repository_root}/scripts/wordpress-hooks"
target="${repository_root}/packages/cli/project-api/wordpresshx/CoreHooks.hx"

for command_name in docker haxelib python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "generate.sh requires ${command_name}" >&2
    exit 1
  fi
done
formatter_version="$(haxelib run formatter --help 2>&1 | awk '/^Haxe Formatter / {print $3; exit}' || true)"
if [[ "${formatter_version}" != "1.18.0" ]]; then
  echo "generate.sh requires Haxe Formatter 1.18.0, found ${formatter_version:-none}: haxelib install formatter 1.18.0" >&2
  exit 1
fi

image="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1]))["images"]["wordpress70Php84"]["reference"])' \
  "${repository_root}/docker/images.lock.json")"
python3 "${repository_root}/scripts/wordpress/verify-distribution.py" >/dev/null

scratch="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-core-hooks.XXXXXX")"
trap 'rm -rf -- "${scratch}"' EXIT
docker run --rm --network none \
  --volume "${generator_root}:/generator:ro" \
  --entrypoint php \
  "${image}" /generator/extract-core-hooks.php /usr/src/wordpress /generator/overrides.json \
  > "${scratch}/CoreHooks.hx" 2> "${scratch}/summary.txt" || {
  cat "${scratch}/summary.txt" >&2
  exit 1
}
haxelib run formatter -s "${scratch}/CoreHooks.hx" >/dev/null

if [[ "${mode}" == "check" ]]; then
  if ! diff -u "${target}" "${scratch}/CoreHooks.hx" >&2; then
    echo "CoreHooks.hx differs from the generator's output; run: bash scripts/wordpress-hooks/generate.sh" >&2
    exit 1
  fi
  echo "CoreHooks.hx is the generator's output for the pinned WordPress 7.0 source"
else
  cp -f "${scratch}/CoreHooks.hx" "${target}"
  echo "Wrote ${target#"${repository_root}/"}"
fi
cat "${scratch}/summary.txt"
