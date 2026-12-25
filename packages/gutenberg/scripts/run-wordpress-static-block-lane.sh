#!/usr/bin/env bash
set -euo pipefail

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repository_root="$(git -C "${package_root}" rev-parse --show-toplevel)"
compose_file="${repository_root}/docker/wordpress/compose.yml"
playwright_image="mcr.microsoft.com/playwright@sha256:6446946a1d9fd62d9ae501312a2d76a43ee688542b21622056a372959b65d63d"
plugin_root="${1:-}"
tooling_root="${2:-}"
evidence_root="${3:-}"
container_modules="${4:-}"
plugin_slug="wordpresshx-sdk061-static-block"
project_name="${WORDPRESSHX_COMPOSE_PROJECT_NAME:-wordpresshx-sdk061}"

if [[ ! -f "${plugin_root}/blocks/callout/block.json" \
  || ! -f "${plugin_root}/blocks/callout/build/editor.js" \
  || ! -f "${tooling_root}/run-static-block-playwright.mjs" \
  || ! -d "${evidence_root}" \
  || ! -d "${container_modules}" ]]; then
  echo "usage: $0 <generated-plugin-root> <tooling-root> <evidence-root> <node-modules>" >&2
  exit 2
fi
if [[ ! "${project_name}" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
  echo "invalid WORDPRESSHX_COMPOSE_PROJECT_NAME: ${project_name}" >&2
  exit 2
fi
for command_name in docker python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "SDK-061 real static block lane requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null
docker compose version >/dev/null

wordpress_service="wordpress-mysql"
compose=(
  docker compose
  --project-name "${project_name}"
  --file "${compose_file}"
  --profile mysql
)

cleanup() {
  "${compose[@]}" down --volumes --remove-orphans >&2
}
trap cleanup EXIT

python3 "${repository_root}/scripts/docker/check-image-lock.py" >&2
cleanup
bash "${repository_root}/scripts/ci/fetch.sh" "${compose[@]}" pull mysql "${wordpress_service}" >&2
python3 "${repository_root}/scripts/wordpress/verify-distribution.py" >&2
python3 "${repository_root}/scripts/wordpress/start-containers.py" "${compose[@]}" up --detach --wait --wait-timeout 180 mysql "${wordpress_service}" >&2

# shellcheck source=scripts/wordpress/wait-for-wordpress.sh
source "${repository_root}/scripts/wordpress/wait-for-wordpress.sh"
wait_for_wordpress 120 "${compose[@]}" exec --no-TTY "${wordpress_service}"

install_json="$("${compose[@]}" exec --no-TTY "${wordpress_service}" php /opt/wordpresshx/install.php)"
python3 -c '
import json, sys
payload = json.load(sys.stdin)
if payload != {"freshInstall": True, "installed": True, "seed": "sdk-090"}:
    raise SystemExit(f"unexpected install result: {payload!r}")
' <<<"${install_json}"

"${compose[@]}" cp "${plugin_root}" "${wordpress_service}:/var/www/html/wp-content/plugins/${plugin_slug}" >&2
"${compose[@]}" cp \
  "${package_root}/test/static-block-runtime/wordpresshx-sdk061-static-block.php" \
  "${wordpress_service}:/var/www/html/wp-content/plugins/${plugin_slug}/${plugin_slug}.php" >&2
"${compose[@]}" cp \
  "${package_root}/test/static-block-runtime/setup.php" \
  "${wordpress_service}:/opt/wordpresshx/setup-static-block.php" >&2
setup_json="$("${compose[@]}" exec --no-TTY "${wordpress_service}" php /opt/wordpresshx/setup-static-block.php "${plugin_slug}")"
IFS='|' read -r current_post_id legacy_post_id enum_post_id enum_legacy_post_id < <(
  python3 - "${setup_json}" <<'PY'
import json
import sys

payload = json.loads(sys.argv[1])
if payload.get("check") != "wordpresshx-sdk061-static-block-setup-v1":
    raise SystemExit(f"unexpected setup identity: {payload!r}")
if payload.get("pluginActive") is not True or payload.get("wordpressVersion") != "7.0":
    raise SystemExit(f"unexpected static block runtime setup: {payload!r}")
print("|".join(str(payload[key]) for key in ("currentPostId", "legacyPostId", "enumPostId", "enumLegacyPostId")))
PY
)

network_name="${project_name}_default"
docker run --rm --network "${network_name}" --ipc=host \
  --mount "type=bind,src=${tooling_root},dst=/tooling,readonly" \
  --mount "type=bind,src=${container_modules},dst=/tooling/node_modules,readonly" \
  --mount "type=bind,src=${evidence_root},dst=/evidence" \
  -w /tooling "${playwright_image}" \
  node run-static-block-playwright.mjs \
    http://wordpress-mysql "${current_post_id}" "${legacy_post_id}" \
    "${enum_post_id}" "${enum_legacy_post_id}" \
    /evidence/static-block-editor.png /evidence/wordpress-static-block.json

test -s "${evidence_root}/static-block-editor.png"
test -s "${evidence_root}/wordpress-static-block.json"
cleanup
trap - EXIT
echo "SDK-061 real WordPress static block lane passed"
