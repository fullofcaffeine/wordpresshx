#!/usr/bin/env bash
# Tests start-containers.py without Docker: a real lane, run-harness.sh, whose
# database stays unhealthy must show the database's log before it removes the
# containers, and must exit with the status of `docker compose up`.
set -euo pipefail

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
temporary_root="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-start-containers.XXXXXX")"
trap 'rm -rf -- "${temporary_root}"' EXIT
export STUB_ROOT="${temporary_root}"
REAL_PYTHON="$(command -v python3)"
export REAL_PYTHON
mkdir "${temporary_root}/bin"

# The fields follow the Docker Engine API's ContainerInspect.
cat >"${temporary_root}/containers.json" <<'JSON'
[
  {"Id": "database", "Name": "/lane-mariadb-1", "Config": {"Env": ["MARIADB_ROOT_PASSWORD=not-for-the-log"]},
   "State": {"Status": "running", "ExitCode": 0, "OOMKilled": false, "Health": {"Status": "unhealthy", "FailingStreak": 60, "Log": [
     {"Start": "04:11:42", "End": "04:11:43", "ExitCode": 1, "Output": "ERROR 1045 (28000): Access denied\n"},
     {"Start": "04:11:44", "End": "04:11:45", "ExitCode": 1, "Output": "ERROR 2002 (HY000): cannot connect\n"}]}}},
  {"Id": "wordpress", "Name": "/lane-wordpress-mariadb-1", "State": {"Status": "created", "ExitCode": 0}},
  {"Id": "healthy", "Name": "/lane-healthy-1", "State": {"Status": "running", "ExitCode": 0, "Health": {"Status": "healthy", "Log": []}}},
  {"Id": "unchecked", "Name": "/lane-unchecked-1", "State": {"Status": "running", "ExitCode": 0}}
]
JSON
cat >"${temporary_root}/bin/docker" <<'STUB'
#!/usr/bin/env bash
echo "$*" >>"${STUB_ROOT}/calls"
case "$*" in
  *" up "*) echo "the output of up"; exit "${STUB_UP_STATUS}" ;;
  *" ps --all --quiet") printf 'database\nwordpress\nhealthy\nunchecked\n' ;;
  "inspect database wordpress healthy unchecked") cat "${STUB_ROOT}/containers.json" ;;
  "logs "*) echo "stdout of ${!#}"; echo "stderr of ${!#}" >&2 ;;
esac
STUB
# The lane's check of the WordPress image needs the real image.
cat >"${temporary_root}/bin/python3" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == */verify-distribution.py ]] && exit 0
exec "${REAL_PYTHON}" "$@"
STUB
chmod +x "${temporary_root}/bin/docker" "${temporary_root}/bin/python3"
export PATH="${temporary_root}/bin:${PATH}"

fail() {
  echo "start-containers test failed: $1" >&2
  cat "${temporary_root}/stderr" "${temporary_root}/calls" >&2
  exit 1
}

# The lane fails with the status of `up`, and shows the two containers that did not start.
status=0
STUB_UP_STATUS=7 bash "${repository_root}/scripts/wordpress/run-harness.sh" mariadb \
  >"${temporary_root}/stdout" 2>"${temporary_root}/stderr" || status=$?
[[ "${status}" -eq 7 ]] || fail "expected exit status 7, got ${status}"
[[ ! -s "${temporary_root}/stdout" ]] || fail "the lane wrote to stdout"
for expected in \
  "lane-mariadb-1: unhealthy" \
  "exit 1: ERROR 1045 (28000): Access denied" \
  "exit 1: ERROR 2002 (HY000): cannot connect" \
  "stdout of database" "stderr of database" \
  "lane-wordpress-mariadb-1: created" "stderr of wordpress"; do
  grep -qF -- "${expected}" "${temporary_root}/stderr" || fail "missing: ${expected}"
done
if grep -qE "lane-healthy|lane-unchecked|not-for-the-log" "${temporary_root}/stderr"; then
  fail "it shows a container that started, or a password"
fi
# The log is read before the clean-up; the lane also cleans up before it starts.
[[ "$(grep -oE "^logs| up | down " "${temporary_root}/calls" | tr -d ' \n')" == "downuplogslogsdown" ]] \
  || fail "the lane removed the containers before it read their logs, or started them twice"

# Containers that start: only `up` runs, and its output stays where the lane sends it.
: >"${temporary_root}/calls"
STUB_UP_STATUS=0 python3 "${repository_root}/scripts/wordpress/start-containers.py" docker compose up --wait \
  >"${temporary_root}/stdout" 2>"${temporary_root}/stderr" || fail "it failed although up passed"
[[ "$(<"${temporary_root}/calls")" == "compose up --wait" ]] || fail "it called more than up"
[[ "$(<"${temporary_root}/stdout")" == "the output of up" && ! -s "${temporary_root}/stderr" ]] || fail "it changed the output of up"

echo "start-containers tests passed"
