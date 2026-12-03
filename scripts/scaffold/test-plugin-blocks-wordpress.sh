#!/usr/bin/env bash
set -euo pipefail

# Install `wphx build` plugins, each with one static block, on WordPress 7.0.
# For every plugin, prove that WordPress registered the block from the
# generated block.json with the bundle's editor script, dependencies, and
# version. For the first plugin, also prove that the editor saves the block and
# the public page renders its saved markup.
#
# usage: test-plugin-blocks-wordpress.sh <dependencies-json>
#          (<generated-plugin-dir> <slug> <block-name> <version>)...

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
compose_file="${repository_root}/docker/wordpress/compose.yml"
playwright_image="mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
node_modules="${repository_root}/packages/gutenberg/build-tooling/node_modules"
expected_dependencies="${1:-}"
project_name="wordpresshx-plugin-blocks-$$"
shift || true
if (( $# == 0 || $# % 4 != 0 )); then
  echo "usage: $0 <dependencies-json> (<generated-plugin-dir> <slug> <block-name> <version>)..." >&2
  exit 2
fi
plugin_dirs=()
slugs=()
block_names=()
versions=()
while (( $# > 0 )); do
  plugin_dir="$1" slug="$2" block_name="$3" version="$4"
  shift 4
  if [[ ! -d "${plugin_dir}" ]] || [[ -L "${plugin_dir}" ]] || [[ ! -f "${plugin_dir}/${slug}.php" ]]; then
    echo "generated plugin must be a real directory with ${slug}.php: ${plugin_dir}" >&2
    exit 2
  fi
  if [[ ! "${slug}" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || [[ ! "${block_name}" =~ ^[a-z][a-z0-9-]*/[a-z][a-z0-9-]*$ ]] || [[ ! "${version}" =~ ^[0-9a-f]{20}$ ]]; then
    echo "invalid slug, block name, or bundle version" >&2
    exit 2
  fi
  plugin_dirs+=("$(cd "${plugin_dir}" && pwd -P)")
  slugs+=("${slug}")
  block_names+=("${block_name}")
  versions+=("${version}")
done
if [[ ! -f "${node_modules}/playwright/package.json" ]]; then
  echo "install the Gutenberg build tooling first: npm --prefix packages/gutenberg/build-tooling ci --ignore-scripts" >&2
  exit 1
fi
for command_name in docker python3; do
  command -v "${command_name}" >/dev/null 2>&1 || {
    echo "plugin block WordPress gate requires ${command_name}" >&2
    exit 1
  }
done
docker info >/dev/null
docker compose version >/dev/null

wordpress_service="wordpress-mariadb"
compose=(
  docker compose
  --project-name "${project_name}"
  --file "${compose_file}"
  --profile mariadb
)
tooling_root="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-plugin-blocks-tooling.XXXXXX")"
cleanup() {
  "${compose[@]}" down --volumes --remove-orphans >&2
  rm -rf -- "${tooling_root}" || echo "could not remove ${tooling_root}" >&2
}

# Run the harness inside WordPress. PHP CLI prints fatal errors to stdout, so
# show the captured output when the request fails.
wordpress_php() {
  local output status
  output="$("${compose[@]}" exec --no-TTY "${wordpress_service}" php /opt/wordpresshx/plugin-blocks-wordpress.php "$@")" && status=0 || status=$?
  if (( status != 0 )); then
    echo "plugin-blocks-wordpress.php $* exited ${status}: ${output}" >&2
    return "${status}"
  fi
  printf '%s' "${output}"
}
trap cleanup EXIT

python3 "${repository_root}/scripts/docker/check-image-lock.py" >&2
"${compose[@]}" down --volumes --remove-orphans >&2
"${compose[@]}" pull mariadb "${wordpress_service}" >&2
python3 "${repository_root}/scripts/wordpress/verify-distribution.py" >&2
"${compose[@]}" up --detach --wait --wait-timeout 180 mariadb "${wordpress_service}" >&2

# shellcheck source=scripts/wordpress/wait-for-wordpress.sh
source "${repository_root}/scripts/wordpress/wait-for-wordpress.sh"
wait_for_wordpress 120 "${compose[@]}" exec --no-TTY "${wordpress_service}"

install_json="$("${compose[@]}" exec --no-TTY "${wordpress_service}" php /opt/wordpresshx/install.php)"
"${compose[@]}" cp "${repository_root}/scripts/scaffold/plugin-blocks-wordpress.php" \
  "${wordpress_service}:/opt/wordpresshx/plugin-blocks-wordpress.php" >&2
records="${tooling_root}/records.tsv"
for index in "${!plugin_dirs[@]}"; do
  "${compose[@]}" cp "${plugin_dirs[index]}" "${wordpress_service}:/var/www/html/wp-content/plugins/${slugs[index]}" >&2
  activation_json="$(wordpress_php activate "${slugs[index]}" "${block_names[index]}")"
  printf 'activation\t%s\t%s\t%s\t%s\n' "${slugs[index]}" "${block_names[index]}" "${versions[index]}" "${activation_json}" >>"${records}"
done
# Probe after every plugin is active, so each request loads all of them, as on a real site.
for index in "${!plugin_dirs[@]}"; do
  probe_json="$(wordpress_php probe "${slugs[index]}" "${block_names[index]}")"
  printf 'probe\t%s\t%s\t%s\t%s\n' "${slugs[index]}" "${block_names[index]}" "${versions[index]}" "${probe_json}" >>"${records}"
done

cp -f "${repository_root}/scripts/scaffold/plugin-blocks-playwright.mjs" "${tooling_root}/plugin-blocks-playwright.mjs"
playwright_status=0
docker run --rm --network "${project_name}_default" --ipc=host \
  --mount "type=bind,src=${tooling_root},dst=/tooling" \
  --mount "type=bind,src=${node_modules},dst=/tooling/node_modules,readonly" \
  -w /tooling "${playwright_image}" \
  node plugin-blocks-playwright.mjs http://wordpress-mariadb "${block_names[0]}" /tooling/editor-evidence.json >&2 \
  || playwright_status=$?
if (( playwright_status != 0 )); then
  echo "the Playwright editor check exited ${playwright_status} (137 means the container was killed)" >&2
  exit 1
fi

python3 - "${expected_dependencies}" "${install_json}" "${records}" "${tooling_root}/editor-evidence.json" <<'PY'
import json
import sys

dependencies_source, install_source, records_path, editor_path = sys.argv[1:]
install = json.loads(install_source)
with open(editor_path, encoding="utf-8") as handle:
    editor = json.load(handle)
if install != {"freshInstall": True, "installed": True, "seed": "sdk-090"}:
    raise SystemExit(f"unexpected clean install: {install!r}")
blocks = []
with open(records_path, encoding="utf-8") as handle:
    for line in handle:
        kind, slug, block_name, version, document_source = line.rstrip("\n").split("\t")
        document = json.loads(document_source)
        if kind == "activation":
            if document != {"activationOutputBytes": 0, "pluginActive": True}:
                raise SystemExit(f"generated plugin {slug} activation failed: {document!r}")
            continue
        if document.get("wordpressVersion") != "7.0" or document.get("pluginActive") is not True:
            raise SystemExit(f"unexpected WordPress runtime for {slug}: {document!r}")
        # WordPress names a block.json script handle <namespace>-<name>-editor-script
        # (generate_block_asset_handle) and reads its dependencies and version from
        # the adjacent editor.asset.php. WP_Block_Type keeps no block.json "version".
        handle = block_name.replace("/", "-") + "-editor-script"
        expected_block = {
            "category": "text",
            "description": "A short note written in Haxe.",
            "editorScriptHandles": [handle],
            "title": "Typed note",
        }
        if document.get("block") != expected_block:
            raise SystemExit(f"WordPress registered a different {block_name}: {document.get('block')!r}")
        directory = block_name.split("/", 1)[1]
        expected_script = {
            "deps": json.loads(dependencies_source),
            "src": f"http://wordpress-mariadb/wp-content/plugins/{slug}/blocks/{directory}/editor.js",
            "ver": version,
        }
        if document.get("scripts") != {handle: expected_script}:
            raise SystemExit(f"WordPress registered a different editor script for {block_name}: {document.get('scripts')!r}")
        blocks.append({"block": block_name, "editorScript": handle})
if len(blocks) == 0:
    raise SystemExit("no block was probed")
if editor.get("outcome") != "passed":
    raise SystemExit(f"editor check failed: {editor!r}")
print(json.dumps({
    "check": "wordpresshx-plugin-blocks-wordpress-v2",
    "blocks": blocks,
    "editor": "insert-publish-reload-valid",
    "frontEnd": "saved-markup-rendered",
    "wordpress": "7.0",
    "outcome": "passed",
}, sort_keys=True, separators=(",", ":")))
PY
