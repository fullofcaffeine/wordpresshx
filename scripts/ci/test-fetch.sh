#!/usr/bin/env bash
set -euo pipefail

# Test scripts/ci/fetch.sh with fake commands; nothing here uses the network.
# The cases: a fetch that fails twice and then succeeds, one that always
# fails, one that hangs and is stopped at the time limit of each attempt, and
# a command that does not exist (not tried again). The hanging fetch runs with
# GNU timeout and again with the perl fallback that macOS without coreutils
# uses.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
fetch="${repository_root}/scripts/ci/fetch.sh"
temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
work="$(mktemp -d "${temporary_parent}/wordpresshx-fetch-test.XXXXXX")"
cleanup() {
  case "${work}" in
    "${temporary_parent}"/wordpresshx-fetch-test.*) rm -rf -- "${work}" ;;
    *) echo "refusing to remove unexpected temporary path: ${work}" >&2 ;;
  esac
}
trap cleanup EXIT

# Only the hanging fetches need a short limit: a busy computer can take more
# than a second to start a fake command.
export WPHX_FETCH_ATTEMPT_SECONDS=60
export WPHX_FETCH_BACKOFF_SECONDS=0

mkdir -p "${work}/bin" "${work}/no-timeout-bin"
# flaky <calls file> <failures>: record the call, and fail until it has been
# called <failures> times.
cat >"${work}/bin/flaky" <<'FAKE'
#!/usr/bin/env bash
printf 'call\n' >>"$1"
(($(wc -l <"$1") > $2))
FAKE
# hang <calls file>: record the call, then wait far longer than the limit.
cat >"${work}/bin/hang" <<'FAKE'
#!/usr/bin/env bash
printf 'call\n' >>"$1"
exec sleep 60
FAKE
chmod +x "${work}/bin/flaky" "${work}/bin/hang"
export PATH="${work}/bin:${PATH}"

# No timeout or gtimeout on this PATH, so fetch.sh uses perl.
for tool in bash perl sleep; do
  ln -s "$(command -v "${tool}")" "${work}/no-timeout-bin/${tool}"
done
ln -s "${work}/bin/hang" "${work}/no-timeout-bin/hang"

calls="${work}/calls"
output="${work}/output"
fail() {
  echo "fetch.sh test: $1" >&2
  sed 's/^/  | /' "${output}" >&2
  exit 1
}
# run_fetch <name> <expected status> <expected calls> <command>...: run fetch.sh
# and check its exit status and how often it ran the command.
run_fetch() {
  local name="$1" expected_status="$2" expected_calls="$3" status=0
  shift 3
  : >"${calls}"
  "$@" >"${output}" 2>&1 || status=$?
  ((status == expected_status)) || fail "${name}: exit status ${status}, expected ${expected_status}"
  (($(wc -l <"${calls}") == expected_calls)) || fail "${name}: ran the command $(wc -l <"${calls}" | tr -d ' ') times, expected ${expected_calls}"
}
last_line() {
  tail -n 1 "${output}"
}

run_fetch "fails twice, then succeeds" 0 3 bash "${fetch}" flaky "${calls}" 2
grep -Fqx "network fetch attempt 1 of 3 failed with exit status 1: flaky ${calls} 2" "${output}" \
  || fail "fails twice, then succeeds: no message for attempt 1"
grep -Fqx "network fetch attempt 2 of 3 failed with exit status 1: flaky ${calls} 2" "${output}" \
  || fail "fails twice, then succeeds: no message for attempt 2"
! grep -Fq "network fetch failed" "${output}" || fail "fails twice, then succeeds: reported a failure"

run_fetch "always fails" 1 3 bash "${fetch}" flaky "${calls}" 99
[[ "$(last_line)" == "network fetch failed after 3 attempts: flaky ${calls} 99" ]] \
  || fail "always fails: the last line does not name the fetch"

# A limit that did not work would let each attempt run its full 60 s.
export WPHX_FETCH_ATTEMPT_SECONDS=1
started="${SECONDS}"
run_fetch "hangs (timeout)" 124 3 bash "${fetch}" hang "${calls}"
((SECONDS - started < 20)) || fail "hangs (timeout): took $((SECONDS - started)) s, not about 3 s"
grep -Fqx "network fetch attempt 3 of 3 stalled and was stopped after 1 s: hang ${calls}" "${output}" \
  || fail "hangs (timeout): no message for the stopped attempt"
[[ "$(last_line)" == "network fetch failed after 3 attempts: hang ${calls}" ]] \
  || fail "hangs (timeout): the last line does not name the fetch"

started="${SECONDS}"
run_fetch "hangs (perl)" 142 3 env PATH="${work}/no-timeout-bin" bash "${fetch}" hang "${calls}"
((SECONDS - started < 20)) || fail "hangs (perl): took $((SECONDS - started)) s, not about 3 s"
grep -Fqx "network fetch attempt 3 of 3 stalled and was stopped after 1 s: hang ${calls}" "${output}" \
  || fail "hangs (perl): no message for the stopped attempt"
[[ "$(last_line)" == "network fetch failed after 3 attempts: hang ${calls}" ]] \
  || fail "hangs (perl): the last line does not name the fetch"

export WPHX_FETCH_ATTEMPT_SECONDS=60
run_fetch "missing command" 127 0 bash "${fetch}" wordpresshx-no-such-command
! grep -Fq "network fetch" "${output}" || fail "missing command: was reported as a network fetch"

# scripts/security/run-gitleaks.sh fetches the Beads ref through fetch.sh. Only
# that fetch is tried again: a fetch that keeps failing fails the check before
# any scan, and a scan that finds something runs once. The fake git answers
# every command but fetch; both fakes record their calls.
mkdir -p "${work}/scan-bin"
cat >"${work}/scan-bin/git" <<'FAKE'
#!/usr/bin/env bash
[[ "${1:-}" != "-C" ]] || shift 2
case "$1" in
  rev-parse) echo "${FAKE_ROOT}" ;;
  fetch)
    printf 'call\n' >>"${FAKE_CALLS}"
    (($(wc -l <"${FAKE_CALLS}") > FAKE_FETCH_FAILURES)) || exit 128
    ;;
esac
FAKE
cat >"${work}/scan-bin/gitleaks" <<'FAKE'
#!/usr/bin/env bash
if [[ "$1" == version ]]; then echo 8.30.0; exit 0; fi
printf 'call\n' >>"${FAKE_SCANS}"
exit "${FAKE_SCAN_STATUS}"
FAKE
chmod +x "${work}/scan-bin/git" "${work}/scan-bin/gitleaks"
scans="${work}/scans"
# run_scan <name> <expected status> <expected fetches> <expected scans> <failing fetches> <scan status>
run_scan() {
  : >"${scans}"
  run_fetch "$1" "$2" "$3" env PATH="${work}/scan-bin:${PATH}" \
    FAKE_ROOT="${work}" FAKE_CALLS="${calls}" FAKE_SCANS="${scans}" FAKE_FETCH_FAILURES="$5" FAKE_SCAN_STATUS="$6" \
    bash "${repository_root}/scripts/security/run-gitleaks.sh"
  (($(wc -l <"${scans}") == $4)) || fail "$1: scanned $(wc -l <"${scans}" | tr -d ' ') times, expected $4"
}
run_scan "secret scan, the ref fetch fails twice" 0 3 1 2 0
run_scan "secret scan, the ref fetch always fails" 128 3 0 99 0
run_scan "secret scan, the scan finds a secret" 1 1 1 0 1

# The example helper may fetch the locked WP-CLI image. A command inside it
# must run at most once, even if it exits with the same status as a failed pull.
cat >"${work}/bin/docker" <<'FAKE'
#!/usr/bin/env bash
set -eu
case "$1" in
  image)
    [[ "$*" == "image inspect ${FAKE_IMAGE}" && "${FAKE_CACHED}" == yes ]]
    ;;
  pull)
    [[ "$2" == "${FAKE_IMAGE}" ]]
    printf 'pull\n' >>"${FAKE_CALLS}"
    (($(wc -l <"${FAKE_CALLS}") > FAKE_FETCH_FAILURES)) || exit 1
    ;;
  run)
    printf 'run\n' >>"${FAKE_RUNS}"
    [[ " $* " == *" --pull=never "* && " $* " == *" --network none "* ]]
    [[ "$*" == *" ${FAKE_IMAGE} wp i18n make-pot /work/example" ]]
    exit "${FAKE_WP_STATUS}"
    ;;
  *) exit 2 ;;
esac
FAKE
chmod +x "${work}/bin/docker"
runs="${work}/runs"
# run_wp <name> <status> <pulls> <runs> <cached> <failing pulls> <command status>
run_wp() {
  : >"${runs}"
  run_fetch "$1" "$2" "$3" env PYTHONPATH="${repository_root}/scripts/examples" \
    FAKE_CALLS="${calls}" FAKE_RUNS="${runs}" FAKE_CACHED="$5" FAKE_FETCH_FAILURES="$6" FAKE_WP_STATUS="$7" \
    python3 -B -c '
import json, os, sys
from pathlib import Path
import wp_i18n
os.environ["FAKE_IMAGE"] = json.loads((wp_i18n.ROOT / "docker/images.lock.json").read_text())["images"]["wpCli212Php84"]["reference"]
wp_i18n.wp_cli(Path(sys.argv[1]), "i18n", "make-pot", "/work/example")
' "${work}"
  (($(wc -l <"${runs}") == $4)) || fail "$1: unexpected WP-CLI run count"
}
run_wp "WP-CLI, image missing then pull succeeds" 0 2 1 no 1 0
run_wp "WP-CLI, image already cached" 0 0 1 yes 0 0
run_wp "WP-CLI, pull always fails" 1 3 0 no 99 0
run_wp "WP-CLI, command fails" 1 1 1 no 0 1
grep -Fq "wp i18n make-pot /work/example failed" "${output}" || fail "WP-CLI failure was hidden"

echo "fetch.sh check passed: 5 fetch cases, 3 secret scan cases and 4 WP-CLI cases"
