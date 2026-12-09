#!/usr/bin/env bash
set -euo pipefail

# Generate packages/cli/project-api/wordpresshx/plan/CoreOptions.hx, the
# option names that WordPress 7.0 names literally in its own source, from the
# WordPress source in the repository's pinned WordPress 7.0 image:
#
#   bash scripts/wordpress-options/generate.sh           write the file
#   bash scripts/wordpress-options/generate.sh --check   fail when it differs
#
# scripts/wordpress/verify-distribution.py first proves that the image's
# /usr/src/wordpress is the official WordPress 7.0 release tree locked in
# profiles/wp70-release/source.lock.json. extract-core-options.php then reads
# that tree with the image's own PHP, without network, and lists the names
# (its header says which calls it reads). write-core-options.py writes the
# Haxe file, and Haxe Formatter 1.18.0, the version the format guard uses,
# formats it. The same image and generator give the same bytes, so --check
# proves that the committed file is their output.
#
# PluginPlanRules.coreOption refuses these names, case-insensitively, for a
# plugin's settings: saving a settings page would overwrite such an option,
# and deleting the plugin would delete it.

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
generator_root="${repository_root}/scripts/wordpress-options"
target="${repository_root}/packages/cli/project-api/wordpresshx/plan/CoreOptions.hx"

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

scratch="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-core-options.XXXXXX")"
trap 'rm -rf -- "${scratch}"' EXIT
docker run --rm --network none \
  --volume "${generator_root}:/generator:ro" \
  --entrypoint php \
  "${image}" /generator/extract-core-options.php /usr/src/wordpress \
  > "${scratch}/names.txt" 2> "${scratch}/summary.txt" || {
  cat "${scratch}/summary.txt" >&2
  exit 1
}
python3 "${generator_root}/write-core-options.py" "${image}" < "${scratch}/names.txt" > "${scratch}/CoreOptions.hx"
haxelib run formatter -s "${scratch}/CoreOptions.hx" >/dev/null

if [[ "${mode}" == "check" ]]; then
  if ! diff -u "${target}" "${scratch}/CoreOptions.hx" >&2; then
    echo "CoreOptions.hx differs from the generator's output; run: bash scripts/wordpress-options/generate.sh" >&2
    exit 1
  fi
  echo "CoreOptions.hx is the generator's output for the pinned WordPress 7.0 source"
else
  cp -f "${scratch}/CoreOptions.hx" "${target}"
  echo "Wrote ${target#"${repository_root}/"}"
fi
cat "${scratch}/summary.txt"
