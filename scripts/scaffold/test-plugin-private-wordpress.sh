#!/usr/bin/env bash
set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
compose_file="${repository_root}/docker/wordpress/compose.yml"
first_dir="${1:-}"
first_slug="${2:-}"
first_bootstrap="${3:-}"
first_bridge="${4:-}"
first_private="${5:-}"
second_dir="${6:-}"
second_slug="${7:-}"
second_bootstrap="${8:-}"
second_bridge="${9:-}"
second_private="${10:-}"
expected_title="${11:-}"
expected_after_removal="${12:-}"
expected_loose="${13:-}"
first_boot="${14:-}"
second_boot="${15:-}"
# The first plugin built again with its two same-priority callbacks swapped in
# its hooks list, and the hand-written results of both orders.
swapped_dir="${16:-}"
expected_order="${17:-}"
project_name="wordpresshx-sdk024-plugin-$$"

for plugin_dir in "${first_dir}" "${second_dir}" "${swapped_dir}"; do
  if [[ ! -d "${plugin_dir}" ]] || [[ -L "${plugin_dir}" ]]; then
    echo "private plugin fixture must be a real directory" >&2
    exit 2
  fi
done
first_dir="$(cd "${first_dir}" && pwd -P)"
second_dir="$(cd "${second_dir}" && pwd -P)"
swapped_dir="$(cd "${swapped_dir}" && pwd -P)"
python3 - \
  "${first_slug}" "${first_bootstrap}" "${first_bridge}" "${first_private}" \
  "${second_slug}" "${second_bootstrap}" "${second_bridge}" "${second_private}" \
  "${expected_title}" "${expected_after_removal}" "${first_boot}" "${second_boot}" <<'PY'
import re
import sys

values = sys.argv[1:]
first_slug, first_bootstrap, first_bridge, first_private = values[:4]
second_slug, second_bootstrap, second_bridge, second_private = values[4:8]
expected, expected_after_removal = values[8:10]
first_boot, second_boot = values[10:12]
slug_pattern = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
class_pattern = re.compile(r"[A-Za-z_][A-Za-z0-9_]*(?:\\[A-Za-z_][A-Za-z0-9_]*)+")
for slug in (first_slug, second_slug):
    if slug_pattern.fullmatch(slug) is None:
        raise SystemExit("invalid private plugin slug")
for class_name in (first_bootstrap, first_bridge, first_private, second_bootstrap, second_bridge, second_private, first_boot, second_boot):
    if class_pattern.fullmatch(class_name) is None:
        raise SystemExit("invalid private plugin class")
for title in (expected, expected_after_removal):
    if not title or any(character in title for character in "\r\n\x00"):
        raise SystemExit("invalid expected private title")
PY
if [[ ! -f "${first_dir}/${first_slug}.php" ]] || [[ ! -f "${second_dir}/${second_slug}.php" ]] \
  || [[ ! -f "${swapped_dir}/${first_slug}.php" ]]; then
  echo "generated private plugin root is missing" >&2
  exit 2
fi
for command_name in docker python3; do
  command -v "${command_name}" >/dev/null 2>&1 || {
    echo "private plugin WordPress gate requires ${command_name}" >&2
    exit 1
  }
done
docker info >/dev/null
docker compose version >/dev/null

compose=(
  docker compose
  --project-name "${project_name}"
  --file "${compose_file}"
  --profile mariadb
)

cleanup() {
  "${compose[@]}" down --volumes --remove-orphans >&2 || true
}
trap cleanup EXIT

python3 "${repository_root}/scripts/docker/check-image-lock.py" >&2
cleanup
bash "${repository_root}/scripts/ci/fetch.sh" "${compose[@]}" pull mariadb wordpress-mariadb >&2
python3 "${repository_root}/scripts/wordpress/verify-distribution.py" >&2
python3 "${repository_root}/scripts/wordpress/start-containers.py" "${compose[@]}" up --detach --wait --wait-timeout 180 mariadb wordpress-mariadb >&2

# shellcheck source=scripts/wordpress/wait-for-wordpress.sh
source "${repository_root}/scripts/wordpress/wait-for-wordpress.sh"
wait_for_wordpress 120 "${compose[@]}" exec --no-TTY wordpress-mariadb

install_json="$("${compose[@]}" exec --no-TTY wordpress-mariadb php /opt/wordpresshx/install.php)"
"${compose[@]}" cp "${first_dir}" "wordpress-mariadb:/var/www/html/wp-content/plugins/${first_slug}" >&2
"${compose[@]}" cp "${second_dir}" "wordpress-mariadb:/var/www/html/wp-content/plugins/${second_slug}" >&2
"${compose[@]}" cp "${repository_root}/compiler/wordpress/runtime/activate-plugin.php" \
  wordpress-mariadb:/opt/wordpresshx/activate-plugin.php >&2
"${compose[@]}" cp "${repository_root}/scripts/scaffold/plugin-private-wordpress.php" \
  wordpress-mariadb:/opt/wordpresshx/plugin-private-wordpress.php >&2

first_activation="$("${compose[@]}" exec --no-TTY wordpress-mariadb php \
  /opt/wordpresshx/activate-plugin.php "${first_slug}/${first_slug}.php" "${first_bootstrap}")"
second_activation="$("${compose[@]}" exec --no-TTY wordpress-mariadb php \
  /opt/wordpresshx/activate-plugin.php "${second_slug}/${second_slug}.php" "${second_bootstrap}")"
probe_json="$("${compose[@]}" exec --no-TTY wordpress-mariadb php \
  /opt/wordpresshx/plugin-private-wordpress.php \
  "${first_slug}/${first_slug}.php" "${second_slug}/${second_slug}.php" \
  "${first_bootstrap}" "${second_bootstrap}" "${first_bridge}" "${second_bridge}" \
  "${first_private}" "${second_private}")"
health_json="$("${compose[@]}" exec --no-TTY wordpress-mariadb php /opt/wordpresshx/health.php)"

# Both plugins must leave PHP error handling and the multibyte encoding to
# WordPress: an ordinary must-use plugin's warnings and notices behave as
# with no plugin active, with WP_DEBUG off and on, and the encoding stays
# UTF-8 (scripts/scaffold/error_probe.py). init boots both private runtimes
# during WordPress's load, through countInit. Then, on a site whose
# blog_charset is not UTF-8 and on a PHP without mbstring, neither plugin may
# start its private runtime or change the encoding, and both must say why.
error_handling_json="$(python3 - "${repository_root}/scripts/scaffold" "${expected_title}" "${expected_loose}" \
  "${first_slug}/${first_slug}.php" "${second_slug}/${second_slug}.php" "${first_boot}" "${second_boot}" \
  "${first_activation}" "${second_activation}" "${compose[@]}" <<'PY'
import json
import sys

sys.path.insert(0, sys.argv[1])
import error_probe  # noqa: E402

expected_title, expected_loose_source, first_plugin, second_plugin, first_boot, second_boot = sys.argv[2:8]
first_activation, second_activation = (json.loads(source) for source in sys.argv[8:10])
compose = sys.argv[10:]
one_argument = json.loads(expected_loose_source)["oneArgument"]
plan = {
    "bootClasses": [first_boot, second_boot],
    "steps": [
        {"label": "load", "entry": "load"},
        {"label": "title", "entry": "filter", "hook": "the_title", "args": ["seed", 7]},
        # One argument: each filterTitle adapter skips its callback and reports through _doing_it_wrong().
        {"label": "mismatch", "entry": "filter", "hook": "the_title", "args": ["seed"]},
    ],
}


def doing_it_wrong(call: dict[str, str]) -> str:
    """The E_USER_NOTICE that _doing_it_wrong() and wp_trigger_error() raise with WP_DEBUG (wp-includes/functions.php)."""
    return (
        f"Notice: Function {call['function']} was called <strong>incorrectly</strong>. {call['message']} Please see "
        '<a href="https://developer.wordpress.org/advanced-administration/debug/debug-wordpress/">Debugging in WordPress</a> '
        f"for more information. (This message was added in version {call['version']}.) (functions.php)"
    )


def expected(label: str, debug: bool, plugins: bool) -> tuple[object, list[str]]:
    if label == "load":
        return None, []
    if not plugins:
        return "seed", []
    if label == "title":
        return expected_title, []
    return one_argument["title"], [doing_it_wrong(call) for call in one_argument["doingItWrong"]] if debug else []


error_probe.install(compose, "wordpress-mariadb")
results = error_probe.run(compose, "wordpress-mariadb", plan)
error_handling = error_probe.check(results, plan, [first_plugin, second_plugin], expected)
plugins = [
    {"file": first_plugin, "name": first_activation["header"]["Name"], "slug": first_plugin.split("/")[0]},
    {"file": second_plugin, "name": second_activation["header"]["Name"], "slug": second_plugin.split("/")[0]},
]
requirements = error_probe.check_requirements(compose, "wordpress-mariadb", plan, plugins, expected)
print(json.dumps({**error_handling, "runtimeRequirements": requirements}, sort_keys=True))
PY
)"

# Same-priority order. Each plugin registers two callbacks on its own filter,
# which the expected order names, at one priority, and each appends its mark to
# the value. WordPress runs the callbacks of one priority in the order
# add_filter added them. Apply both filters; then replace the first plugin
# with its build whose hooks list names the two callbacks in the other order,
# and apply them again.
read -r -a order_hooks <<<"$(python3 -c 'import json, sys; print(*json.loads(sys.argv[1])["declared"])' "${expected_order}")"
"${compose[@]}" cp "${repository_root}/scripts/scaffold/plugin-hook-order-wordpress.php" \
  wordpress-mariadb:/opt/wordpresshx/plugin-hook-order-wordpress.php >&2
declared_order_json="$("${compose[@]}" exec --no-TTY wordpress-mariadb php \
  /opt/wordpresshx/plugin-hook-order-wordpress.php "${order_hooks[@]}")"
"${compose[@]}" exec --no-TTY wordpress-mariadb rm -rf "/var/www/html/wp-content/plugins/${first_slug}" >&2
"${compose[@]}" cp "${swapped_dir}" "wordpress-mariadb:/var/www/html/wp-content/plugins/${first_slug}" >&2
swapped_order_json="$("${compose[@]}" exec --no-TTY wordpress-mariadb php \
  /opt/wordpresshx/plugin-hook-order-wordpress.php "${order_hooks[@]}")"

result="$(python3 - "${expected_title}" "${expected_after_removal}" "${expected_loose}" "${install_json}" "${first_activation}" "${second_activation}" "${probe_json}" "${health_json}" "${error_handling_json}" "${expected_order}" "${declared_order_json}" "${swapped_order_json}" <<'PY'
import json
import sys

expected, expected_after_removal, expected_loose_source, install_source, first_source, second_source, probe_source, health_source, error_handling_source = sys.argv[1:10]
expected_order = json.loads(sys.argv[10])
observed_order = {"declared": json.loads(sys.argv[11]), "swapped": json.loads(sys.argv[12])}
expected_loose = json.loads(expected_loose_source)
install = json.loads(install_source)
first = json.loads(first_source)
second = json.loads(second_source)
probe = json.loads(probe_source)
health = json.loads(health_source)
if install != {"freshInstall": True, "installed": True, "seed": "sdk-090"}:
    raise SystemExit(f"unexpected clean install: {install!r}")
for activation in (first, second):
    if activation.get("error") is not None or activation.get("outputBytes") != 0:
        raise SystemExit(f"private plugin activation failed: {activation!r}")
    if activation.get("active") is not True or activation.get("booted") is not True:
        raise SystemExit(f"private plugin did not remain active and booted: {activation!r}")
if not all(probe.get(key) is True for key in ("firstBooted", "secondBooted", "firstPrivateLoaded", "secondPrivateLoaded")):
    raise SystemExit(f"private plugin coexistence failed: {probe!r}")
# The adapter accepts its arguments loosely and checks them itself.
signature = {"parameters": [None, None], "return": None}
if probe.get("firstSignature") != signature or probe.get("secondSignature") != signature:
    raise SystemExit(f"private plugin public ABI differed: {probe!r}")
if probe.get("filteredTitle") != expected:
    raise SystemExit(f"private plugin behavior differed: {probe!r}")
# WordPress documents has_action/has_filter as returning the registered
# priority, accepted_args as the count passed to add_action/add_filter, and
# did_action as the number of times the action fired in this request.
expected_hooks = {
    "countInitAction": 10,
    "countInitAcceptedArgs": 0,
    "filterTitleFilter": 10,
    "filterTitleAcceptedArgs": 2,
    "bracketTitleFilter": 5,
    "bracketTitleAcceptedArgs": 1,
    "initFired": 1,
}
if probe.get("hooks") != expected_hooks:
    raise SystemExit(f"generated hook registrations differ from the native WordPress view: {probe!r}")
# remove_filter matches the callback and the exact priority, and reports
# whether it removed anything.
expected_removal = {
    "wrongPriority": False,
    "exactPriority": True,
    "remainingFilter": False,
    "filteredTitle": expected_after_removal,
}
if probe.get("removal") != expected_removal:
    raise SystemExit(f"generated hook callback was not removable by native identity: {probe!r}")
# Callers that pass fewer arguments or null must not cause a fatal error.
if probe.get("loose") != expected_loose:
    raise SystemExit(f"loose hook callers were not handled as expected: {probe.get('loose')!r}")
if probe.get("pluginErrors") != []:
    raise SystemExit(f"plugin code raised PHP errors for loose callers: {probe.get('pluginErrors')!r}")
if probe.get("wordpressVersion") != "7.0" or health.get("wordpressVersion") != "7.0":
    raise SystemExit(f"unexpected WordPress runtime: {probe!r} {health!r}")
if set(probe.get("active", {}).values()) != {True}:
    raise SystemExit(f"private plugins were not both active: {probe!r}")
error_handling = json.loads(error_handling_source)
if error_handling.get("outcome") != "passed" or error_handling.get("runtimeRequirements", {}).get("outcome") != "passed":
    raise SystemExit(f"error handling or runtime requirement check did not pass: {error_handling!r}")
if set(expected_order) != {"declared", "swapped"}:
    raise SystemExit(f"invalid expected same-priority order: {expected_order!r}")
for stage, observed in observed_order.items():
    if observed != {"trails": expected_order[stage], "wordpressVersion": "7.0"}:
        raise SystemExit(f"callbacks at one priority did not run in hooks list order ({stage}): {observed!r}")
print(json.dumps({
    "check": "wordpresshx-sdk024-private-wordpress-v1",
    "errorHandling": error_handling,
    "filteredTitle": probe["filteredTitle"],
    "filteredTitleAfterRemoval": probe["removal"]["filteredTitle"],
    "hookOrder": {stage: observed["trails"] for stage, observed in observed_order.items()},
    "hooks": probe["hooks"],
    "looseCallers": {case: value["title"] for case, value in probe["loose"].items()},
    "outcome": "passed",
    "wordpress": "7.0",
}, sort_keys=True, separators=(",", ":")))
PY
)"

cleanup
trap - EXIT
printf '%s\n' "${result}"
