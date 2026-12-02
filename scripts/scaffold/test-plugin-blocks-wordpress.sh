#!/usr/bin/env bash
set -euo pipefail

# Install a `wphx build` plugin with one static block on WordPress 7.0, then
# prove that WordPress registered the block from the generated block.json with
# the bundle's editor script, dependencies, and version, and that the editor
# saves the block and the public page renders its saved markup.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
compose_file="${repository_root}/docker/wordpress/compose.yml"
playwright_image="mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
node_modules="${repository_root}/packages/gutenberg/build-tooling/node_modules"
plugin_dir="${1:-}"
slug="${2:-}"
block_name="${3:-}"
expected_dependencies="${4:-}"
expected_version="${5:-}"
project_name="wordpresshx-plugin-blocks-$$"

if [[ ! -d "${plugin_dir}" ]] || [[ -L "${plugin_dir}" ]] || [[ ! -f "${plugin_dir}/${slug}.php" ]]; then
  echo "usage: $0 <generated-plugin-dir> <slug> <block-name> <dependencies-json> <version>" >&2
  exit 2
fi
plugin_dir="$(cd "${plugin_dir}" && pwd -P)"
if [[ ! "${slug}" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || [[ ! "${block_name}" =~ ^[a-z0-9-]+/[a-z0-9-]+$ ]] || [[ ! "${expected_version}" =~ ^[0-9a-f]{20}$ ]]; then
  echo "invalid slug, block name, or bundle version" >&2
  exit 2
fi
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
  rm -rf -- "${tooling_root}"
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
"${compose[@]}" cp "${plugin_dir}" "${wordpress_service}:/var/www/html/wp-content/plugins/${slug}" >&2
"${compose[@]}" cp "${repository_root}/scripts/scaffold/plugin-blocks-wordpress.php" \
  "${wordpress_service}:/opt/wordpresshx/plugin-blocks-wordpress.php" >&2
activation_json="$("${compose[@]}" exec --no-TTY "${wordpress_service}" php \
  /opt/wordpresshx/plugin-blocks-wordpress.php activate "${slug}" "${block_name}")"
probe_json="$("${compose[@]}" exec --no-TTY "${wordpress_service}" php \
  /opt/wordpresshx/plugin-blocks-wordpress.php probe "${slug}" "${block_name}")"

cp -f "${repository_root}/scripts/scaffold/plugin-blocks-playwright.mjs" "${tooling_root}/plugin-blocks-playwright.mjs"
docker run --rm --network "${project_name}_default" --ipc=host \
  --mount "type=bind,src=${tooling_root},dst=/tooling" \
  --mount "type=bind,src=${node_modules},dst=/tooling/node_modules,readonly" \
  -w /tooling "${playwright_image}" \
  node plugin-blocks-playwright.mjs http://wordpress-mariadb "${block_name}" /tooling/editor-evidence.json >&2

python3 - "${slug}" "${block_name}" "${expected_dependencies}" "${expected_version}" \
  "${install_json}" "${activation_json}" "${probe_json}" "${tooling_root}/editor-evidence.json" <<'PY'
import json
import sys

slug, block_name, dependencies_source, version, install_source, activation_source, probe_source, editor_path = sys.argv[1:]
install = json.loads(install_source)
activation = json.loads(activation_source)
probe = json.loads(probe_source)
with open(editor_path, encoding="utf-8") as handle:
    editor = json.load(handle)
if install != {"freshInstall": True, "installed": True, "seed": "sdk-090"}:
    raise SystemExit(f"unexpected clean install: {install!r}")
if activation != {"activationOutputBytes": 0, "pluginActive": True}:
    raise SystemExit(f"generated plugin activation failed: {activation!r}")
if probe.get("wordpressVersion") != "7.0" or probe.get("pluginActive") is not True:
    raise SystemExit(f"unexpected WordPress runtime: {probe!r}")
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
if probe.get("block") != expected_block:
    raise SystemExit(f"WordPress registered a different block: {probe.get('block')!r}")
expected_script = {
    "deps": json.loads(dependencies_source),
    "src": f"http://wordpress-mariadb/wp-content/plugins/{slug}/blocks/note/editor.js",
    "ver": version,
}
if probe.get("scripts") != {handle: expected_script}:
    raise SystemExit(f"WordPress registered a different editor script: {probe.get('scripts')!r}")
if editor.get("outcome") != "passed":
    raise SystemExit(f"editor check failed: {editor!r}")
print(json.dumps({
    "check": "wordpresshx-plugin-blocks-wordpress-v1",
    "block": block_name,
    "editorScript": handle,
    "editor": "insert-publish-reload-valid",
    "frontEnd": "saved-markup-rendered",
    "wordpress": "7.0",
    "outcome": "passed",
}, sort_keys=True, separators=(",", ":")))
PY
