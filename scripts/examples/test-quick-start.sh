#!/usr/bin/env bash
set -euo pipefail

# Run the README quick start without a terminal, from the repository root of
# a checkout whose prerequisites are installed (Lix with Haxe 4.3.7, a Node
# in ^22.17.0 || ^24.11.0 || ^26.1.0, PHP 8, Python 3, curl and Docker with Compose v2):
#
#   npm --prefix packages/cli run build
#   (cd packages/cli && npm link)
#   cd examples/first-vertical
#   wphx build
#   npm test
#   wphx dev
#
# `npm link` writes to a temporary global npm directory, so the test leaves
# the machine's global packages alone. `wphx build` must write the plugin
# ZIP. `npm test` runs `wphx test`, which must pass the example's Haxe tests
# and print the result line of each. The test also creates a new plugin with
# `wphx new plugin`, whose `npm test` must pass too, then adds a test that
# throws: `wphx test` must then exit with status 5 and name that test.
# packages/cli/scripts/test-wphx-test.py then checks the other results of
# `wphx test` with the same wphx, and
# packages/cli/scripts/test-php-quality-reuse.py checks when `wphx build`
# reuses the last passing PHP quality result, and
# packages/cli/scripts/test-diagnostic-positions.py that a Haxe error is
# reported at its real file, line and column. The checks of `wphx dev` that
# need no Docker run as their own CI steps (the editor-dev and dev-warm lanes
# of the haxe job, and the node-range job).
#
# `wphx dev` runs until it prints `✓ wordpress ready at <url>` and the admin
# login under it. Its first build must say that it reused the PHP quality
# result `wphx build` stored, because the generated PHP has not changed. The
# test then asks that site for the plugin's public REST
# route and expects the answer Kitchen.convert gives for 250 grams. It logs
# in to wp-admin over HTTP with the printed user and password, the way the
# login form does, and loads Settings > Recipe Cards as that administrator.
# It stops `wphx dev` with SIGINT, as Ctrl-C does. `wphx dev` must then exit
# with status 130 and leave none of the site's Docker containers or networks
# (found by the Compose project of its .wphx/runtime file), but keep its
# volumes, which hold the site's content for the next `wphx dev`. Expected
# values are written here by hand from the example's source.
#
# A site that `wphx dev` keeps would make the next run of this test start
# from an old site, so the test deletes the example's kept sites, their
# volumes and stored passwords, before `wphx dev` and when it ends.
#
# The README says the quick start takes under five minutes. The test prints
# how long each README command took (for `wphx dev`, until the ready line)
# and fails when they add up to more than 300 s. The checks the README does
# not ask the reader to run (the new plugin, the three Python checks, the HTTP
# checks and the cleanup) are not counted. The check runs once; it has no
# retries.
#
# The build and dev outputs stay in examples/first-vertical, in the paths its
# .gitignore lists, as they do for a reader who follows the quick start.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
example_root="${repository_root}/examples/first-vertical"
temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
test_root="$(mktemp -d "${temporary_parent}/wordpresshx-quick-start.XXXXXX")"
dev_pid=""
cleanup() {
  if [[ -n "${dev_pid}" ]] && kill -0 "${dev_pid}" 2>/dev/null; then
    kill -INT "${dev_pid}" 2>/dev/null || true
    wait "${dev_pid}" 2>/dev/null || true
  fi
  remove_kept_sites
  case "${test_root}" in
    "${temporary_parent}"/wordpresshx-quick-start.*) rm -rf -- "${test_root}" ;;
    *) echo "refusing to remove unexpected quick-start test path" >&2 ;;
  esac
}
trap cleanup EXIT

# remove_kept_sites: delete each site that `wphx dev` keeps for the example,
# found by its stored-password file .wphx/runtime/<Compose project>.site.json.
remove_kept_sites() {
  local site name
  for site in "${example_root}"/.wphx/runtime/wphx-*.site.json; do
    [[ -f "${site}" ]] || continue
    name="$(basename "${site}" .site.json)"
    # Compose finds the site's containers and volumes by their project label;
    # the runtime directory holds no Compose file that it would read instead.
    (cd "${example_root}/.wphx/runtime" && docker compose --project-name "${name}" down --volumes --remove-orphans >/dev/null 2>&1) || true
    rm -f -- "${site}"
  done
}

for command_name in curl docker npm; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "the quick-start check requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null
docker compose version >/dev/null

# timed <name> <command>...: run one README command and record its time.
budget_seconds=300
step_names=()
step_seconds=()
timed() {
  local name="$1"
  shift
  local started="${SECONDS}"
  "$@"
  step_names+=("${name}")
  step_seconds+=("$((SECONDS - started))")
}
step_report() {
  local index total=0 report=""
  for ((index = 0; index < ${#step_names[@]}; index++)); do
    total=$((total + step_seconds[index]))
    report="${report}${report:+, }${step_names[index]} ${step_seconds[index]} s"
  done
  echo "quick start step times: ${report}; total ${total} s (budget ${budget_seconds} s)"
  quick_start_seconds="${total}"
}
link_wphx() {
  (cd packages/cli && npm link --no-audit --no-fund)
}

cd "${repository_root}"
timed "CLI build" npm --prefix packages/cli run build
unset NPM_CONFIG_PREFIX
export npm_config_prefix="${test_root}/npm-global"
timed "npm link" link_wphx
export PATH="${npm_config_prefix}/bin:${PATH}"
if [[ "$(command -v wphx)" != "${npm_config_prefix}/bin/wphx" ]]; then
  echo "npm link did not put wphx on PATH" >&2
  exit 1
fi

cd "${example_root}"
timed "wphx build" wphx build
if [[ ! -f dist/recipe-cards.zip ]]; then
  echo "wphx build did not write dist/recipe-cards.zip" >&2
  exit 1
fi

# expect_lines <output file> <line>...: each line must appear, whole, in the file.
expect_lines() {
  local file="$1"
  shift
  local line
  for line in "$@"; do
    if ! grep -Fxq -- "${line}" "${file}"; then
      echo "expected the line '${line}' in:" >&2
      cat "${file}" >&2
      exit 1
    fi
  done
}

test_output="${test_root}/test-output.txt"
example_test() {
  if ! npm test >"${test_output}" 2>&1; then
    echo "npm test failed in examples/first-vertical" >&2
    cat "${test_output}" >&2
    exit 1
  fi
}
timed "npm test" example_test
expect_lines "${test_output}" \
  "✓ recipe.cards.KitchenTest.convertRoundsToWholeOunces" \
  "✓ recipe.cards.KitchenTest.labelRecipeChangesOnlyRecipeTitles" \
  "✓ recipe.cards.KitchenTest.cleanFooterKeepsSixtyCharactersWithoutEdgeSpaces" \
  "✓ recipe.cards.KitchenTest.cardReadsTheSettings" \
  "✓ recipe.cards.SiteTest.targetIsTyped" \
  "5 passed, 0 failed" \
  "✓ test"

# A new plugin's scaffolded test passes, and a test that throws fails the run.
(
  cd "${test_root}"
  wphx new plugin first-run >/dev/null
  cd first-run
  if ! npm test >"${test_output}" 2>&1; then
    echo "npm test failed in a new plugin" >&2
    cat "${test_output}" >&2
    exit 1
  fi
  expect_lines "${test_output}" "✓ first.run.SiteTest.targetIsTyped" "1 passed, 0 failed"
  cat >test/first/run/BrokenTest.hx <<'HAXE'
package first.run;

final class BrokenTest {
	public static function fails():Void {
		throw new haxe.Exception("deliberate failure");
	}
}
HAXE
  set +e
  wphx test >"${test_output}" 2>&1
  test_status=$?
  set -e
  if ((test_status != 5)); then
    echo "wphx test exited ${test_status} with a failing test, expected 5" >&2
    cat "${test_output}" >&2
    exit 1
  fi
  expect_lines "${test_output}" \
    "✗ first.run.BrokenTest.fails: deliberate failure" \
    "✓ first.run.SiteTest.targetIsTyped" \
    "1 passed, 1 failed"
)
python3 "${repository_root}/packages/cli/scripts/test-wphx-test.py" "$(command -v wphx)"
python3 "${repository_root}/packages/cli/scripts/test-php-quality-reuse.py" "$(command -v wphx)"
python3 "${repository_root}/packages/cli/scripts/test-diagnostic-positions.py" "$(command -v wphx)"

output="${test_root}/dev-output.txt"
errors="${test_root}/dev-errors.txt"
remove_kept_sites
dev_started="${SECONDS}"
wphx dev >"${output}" 2>"${errors}" &
dev_pid=$!
show_dev_output() {
  echo "--- wphx dev output" >&2
  cat "${output}" >&2
  echo "--- wphx dev errors" >&2
  cat "${errors}" >&2
}
# WordPress readiness has its own 240 s limit inside wphx dev; the initial
# build comes before it.
ready_prefix="✓ wordpress ready at "
deadline=$((SECONDS + 420))
until grep -q "^${ready_prefix}" "${output}"; do
  if ! kill -0 "${dev_pid}" 2>/dev/null; then
    echo "wphx dev exited before WordPress was ready" >&2
    show_dev_output
    exit 1
  fi
  if ((SECONDS >= deadline)); then
    echo "wphx dev did not report WordPress ready within 420 s" >&2
    show_dev_output
    exit 1
  fi
  sleep 1
done
step_names+=("wphx dev to ready")
step_seconds+=("$((SECONDS - dev_started))")
step_report
# The generated PHP is the one `wphx build` checked, so the first build of
# wphx dev reuses that result instead of running the PHP tools again.
expect_lines "${output}" \
  "✓ format-and-static-check: reused the last passing PHP quality result (same generated PHP, policy, tools, PHP and wphx)"
site_url="$(grep -m 1 "^${ready_prefix}" "${output}")"
site_url="${site_url#"${ready_prefix}"}"
if [[ ! "${site_url}" =~ ^http://127\.0\.0\.1:[0-9]+/?$ ]]; then
  echo "wphx dev printed an unexpected WordPress address: ${site_url}" >&2
  show_dev_output
  exit 1
fi
answer="$(curl --fail --silent --show-error --max-time 30 "${site_url%/}/?rest_route=/recipe-cards/v1/convert/250")"
if [[ "${answer}" != '{"grams":250,"ounces":9}' ]]; then
  echo "the development site answered ${answer} for /recipe-cards/v1/convert/250" >&2
  show_dev_output
  exit 1
fi

# The three lines after the ready line give the admin login.
login_lines=()
while IFS= read -r line; do
  login_lines+=("${line}")
done < <(grep -A 3 -m 1 "^${ready_prefix}" "${output}" | tail -n 3)
if ((${#login_lines[@]} != 3)) \
  || [[ "${login_lines[0]}" != "  log in at ${site_url%/}/wp-admin/" ]] \
  || [[ "${login_lines[1]}" != "  user: wordpresshx_admin" ]] \
  || [[ ! "${login_lines[2]}" =~ ^\ \ password:\ ([0-9a-f]{64})$ ]]; then
  echo "wphx dev did not print the admin login under the ready line" >&2
  show_dev_output
  exit 1
fi
admin_password="${BASH_REMATCH[1]}"

cookies="${test_root}/cookies.txt"
settings_page="${site_url%/}/wp-admin/options-general.php?page=recipe-cards"
# Without a login, wp-admin sends the visitor to the login form.
anonymous_status="$(curl --silent --output /dev/null --write-out '%{http_code}' --max-time 30 "${settings_page}")"
if [[ "${anonymous_status}" != "302" ]]; then
  echo "the settings page answered ${anonymous_status} without a login, expected 302" >&2
  exit 1
fi
# wp-login.php sets its test cookie on GET and requires it on POST.
curl --fail --silent --show-error --max-time 30 --cookie-jar "${cookies}" --output /dev/null "${site_url%/}/wp-login.php"
login_status="$(curl --silent --show-error --max-time 30 --cookie "${cookies}" --cookie-jar "${cookies}" \
  --output /dev/null --write-out '%{http_code}' \
  --data-urlencode "log=wordpresshx_admin" --data-urlencode "pwd=${admin_password}" \
  --data-urlencode "wp-submit=Log In" --data-urlencode "redirect_to=${site_url%/}/wp-admin/" \
  --data-urlencode "testcookie=1" "${site_url%/}/wp-login.php")"
if [[ "${login_status}" != "302" ]] || ! grep -q "wordpress_logged_in_" "${cookies}"; then
  echo "logging in as wordpresshx_admin with the printed password failed (HTTP ${login_status})" >&2
  exit 1
fi
settings_html="$(curl --fail --silent --show-error --max-time 30 --cookie "${cookies}" "${settings_page}")"
# The generated page method and SettingsIntro.render, with no option saved yet:
# the defaults that CardSettings declares.
expected_page_start='<div class="wrap"><h1>Recipe Cards</h1><div class="recipe-cards-intro"><p>Card footer: <strong>Cooked with Recipe Cards</strong></p><p>Show cooking time: <strong>yes</strong></p></div><form action="options.php" method="post">'
if [[ "${settings_html}" != *"${expected_page_start}"* ]]; then
  echo "Settings > Recipe Cards did not show its heading, intro and form to the administrator" >&2
  exit 1
fi

# The site's Docker resources carry the Compose project named after the one
# wphx-*.compose.json file that wphx dev writes under .wphx/runtime.
compose_files=(.wphx/runtime/wphx-*.compose.json)
if ((${#compose_files[@]} != 1)) || [[ ! -f "${compose_files[0]}" ]]; then
  echo "expected one wphx dev Compose file under .wphx/runtime, found: ${compose_files[*]}" >&2
  exit 1
fi
compose_project="$(basename "${compose_files[0]}" .compose.json)"
filter="label=com.docker.compose.project=${compose_project}"
docker_runtime() {
  docker ps --all --quiet --filter "${filter}"
  docker network ls --quiet --filter "${filter}"
}
volumes_before="$(docker volume ls --quiet --filter "${filter}" | sort)"
if [[ -z "$(docker_runtime)" ]] || [[ -z "${volumes_before}" ]]; then
  echo "found no Docker containers, network or volumes of the running site (${compose_project})" >&2
  exit 1
fi

kill -INT "${dev_pid}"
set +e
wait "${dev_pid}"
dev_status=$?
set -e
dev_pid=""
if ((dev_status != 130)); then
  echo "wphx dev exited ${dev_status} after SIGINT, expected 130" >&2
  show_dev_output
  exit 1
fi
leftover="$(docker_runtime)"
if [[ -n "${leftover}" ]]; then
  echo "Docker containers or networks of ${compose_project} survived Ctrl-C:" >&2
  echo "${leftover}" >&2
  exit 1
fi
volumes_after="$(docker volume ls --quiet --filter "${filter}" | sort)"
if [[ "${volumes_after}" != "${volumes_before}" ]]; then
  echo "Ctrl-C did not keep the volumes of ${compose_project}: before ${volumes_before//$'\n'/ }; after ${volumes_after//$'\n'/ }" >&2
  exit 1
fi
if ((quick_start_seconds > budget_seconds)); then
  echo "the README commands took ${quick_start_seconds} s, more than the ${budget_seconds} s the README promises" >&2
  exit 1
fi
echo "quick start passed in ${quick_start_seconds} s of README commands: wphx built and linked; Recipe Cards built and tested; a new plugin's tests run and fail when a test throws; Recipe Cards served by wphx dev at ${site_url}, its settings page loaded as the printed admin, and its containers stopped and its volumes kept on Ctrl-C"
