#!/usr/bin/env bash
set -euo pipefail

# Test packages/gutenberg/scripts/install-build-tooling.sh with a stub `npm`
# first on PATH. The stub records each call and acts like npm ci: it replaces
# node_modules, and exits with $STUB_NPM_EXIT. Nothing is downloaded. The
# cases: no install yet, an interrupted install (node_modules without the
# marker), a matching marker, a changed lock, a marker for another install
# set, and an npm ci that always fails, which is tried three times.

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
installer="${package_root}/scripts/install-build-tooling.sh"
temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
work="$(mktemp -d "${temporary_parent}/wordpresshx-install-build-tooling.XXXXXX")"
cleanup() {
  case "${work}" in
    "${temporary_parent}"/wordpresshx-install-build-tooling.*) rm -rf -- "${work}" ;;
    *) echo "refusing to remove unexpected temporary path: ${work}" >&2 ;;
  esac
}
trap cleanup EXIT

mkdir -p "${work}/bin" "${work}/tooling"
calls="${work}/npm-calls.txt"
: >"${calls}"
cat >"${work}/bin/npm" <<'STUB'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${STUB_NPM_CALLS}"
if [[ "$1" == "--prefix" ]]; then
  rm -rf -- "$2/node_modules"
  mkdir -p "$2/node_modules/@wordpress/scripts/bin"
  : >"$2/node_modules/@wordpress/scripts/bin/wp-scripts.js"
fi
exit "${STUB_NPM_EXIT:-0}"
STUB
chmod +x "${work}/bin/npm"
export PATH="${work}/bin:${PATH}"
export STUB_NPM_CALLS="${calls}"
export WPHX_FETCH_BACKOFF_SECONDS=0

tooling="${work}/tooling"
marker="${tooling}/node_modules/.wphx-installed-lock"
printf '{"name":"probe","lockfileVersion":3,"packages":{}}\n' >"${tooling}/package-lock.json"

fail() {
  echo "install-build-tooling test: $1" >&2
  echo "--- npm calls" >&2
  cat "${calls}" >&2
  exit 1
}
lock_sha256() {
  node -e 'process.stdout.write(require("node:crypto").createHash("sha256").update(require("node:fs").readFileSync(process.argv[1])).digest("hex"))' "${tooling}/package-lock.json"
}
# run_case <name> <expected npm calls, one per line, or empty> <installer arguments>...
run_case() {
  local name="$1" expected="$2"
  shift 2
  : >"${calls}"
  bash "${installer}" --root "${tooling}" "$@" >"${work}/output.txt" 2>&1 \
    || fail "${name}: the installer failed: $(cat "${work}/output.txt")"
  if [[ "$(cat "${calls}")" != "${expected}" ]]; then
    fail "${name}: expected npm calls '${expected}'"
  fi
}
expect_marker() {
  local name="$1" command="$2"
  [[ -f "${marker}" ]] || fail "${name}: no marker after npm ci"
  if [[ "$(cat "${marker}")" != "package-lock.json sha256 $(lock_sha256)"$'\n'"${command}" ]]; then
    fail "${name}: unexpected marker: $(cat "${marker}")"
  fi
}

production="--prefix ${tooling} ci --omit=dev --ignore-scripts --no-audit --no-fund"
complete="--prefix ${tooling} ci --ignore-scripts --no-audit --no-fund"

run_case "first install" "${production}"
expect_marker "first install" "npm ci --omit=dev"

run_case "matching marker" ""
grep -Fq "nothing to do" "${work}/output.txt" || fail "matching marker: the output does not say nothing is done"

# An npm ci stopped part way: node_modules, even wp-scripts.js, but no marker.
rm -f "${marker}"
run_case "interrupted install" "${production}"
expect_marker "interrupted install" "npm ci --omit=dev"

printf '{"name":"probe","lockfileVersion":3,"packages":{"node_modules/x":{"version":"1.0.0"}}}\n' >"${tooling}/package-lock.json"
run_case "changed lock" "${production}"
expect_marker "changed lock" "npm ci --omit=dev"

printf 'package-lock.json sha256 %s\nnpm ci --omit=dev --stale\n' "$(lock_sha256)" >"${marker}"
run_case "marker for another install command" "${production}"
expect_marker "marker for another install command" "npm ci --omit=dev"

run_case "dependencies install, devDependencies asked for" "${complete}" --full
expect_marker "dependencies install, devDependencies asked for" "npm ci"

run_case "complete install, dependencies asked for" ""
run_case "complete install, complete asked for" "" --full

rm -f "${marker}"
: >"${calls}"
if STUB_NPM_EXIT=1 bash "${installer}" --root "${tooling}" >"${work}/output.txt" 2>&1; then
  fail "failed npm ci: the installer succeeded"
fi
[[ "$(cat "${calls}")" == "${production}"$'\n'"${production}"$'\n'"${production}" ]] \
  || fail "failed npm ci: expected three npm ci calls"
grep -Fqx "network fetch failed after 3 attempts: npm ${production}" "${work}/output.txt" \
  || fail "failed npm ci: the output does not name the failed npm ci"
[[ ! -e "${marker}" ]] || fail "failed npm ci: the marker was written"

echo "build tooling install check passed: 9 cases (first, matching, interrupted, changed lock, other command, install sets, failed npm ci)"
