#!/usr/bin/env bash
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"

bash "${repository_root}/scripts/ci/check-security-tooling.sh"
bash "${repository_root}/scripts/lint/hx-format-guard.sh" --tool-only
bash "${repository_root}/scripts/lint/test-format-haxe-files.sh"
bash "${repository_root}/scripts/lint/local-path-guard-staged.sh" --self-test
bash "${repository_root}/scripts/security/test-local-path-patterns.sh"
bash "${repository_root}/scripts/security/run-gitleaks.sh" --staged

configured_hooks_path="$(git -C "${repository_root}" config --get core.hooksPath || true)"
if [[ "${configured_hooks_path}" != ".beads/hooks" ]]; then
  echo "[hooks-test] ERROR: expected relative core.hooksPath .beads/hooks, found ${configured_hooks_path:-unset}." >&2
  exit 1
fi

temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-hook-test.XXXXXX")"
trap 'rm -rf "${temporary_directory}"' EXIT
printf '%s\n' 'documentation example with no credential' > "${temporary_directory}/safe.txt"
gitleaks dir "${temporary_directory}" --redact --no-banner --config "${repository_root}/.gitleaks.toml"

canary_value="z9Qp2Lm8Vx4Nc7Rt""1Ks6Yw3Hb0Df5GjU"
printf 'api_key = "%s"\n' "${canary_value}" > "${temporary_directory}/canary.txt"
if gitleaks dir "${temporary_directory}" --redact --no-banner --config "${repository_root}/.gitleaks.toml" >/dev/null 2>&1; then
  echo "[hooks-test] ERROR: Gitleaks failed to reject the synthetic credential canary." >&2
  exit 1
fi

# The pre-push hook scans every reachable commit. Gitleaks 8.30 prints
# "0 commits scanned" for that mode even though it reads the history, so prove
# the wrapper catches a credential that exists only in a removed commit.
history="${temporary_directory}/history"
bash "${repository_root}/scripts/hooks/run-without-git-env.sh" sh -c '
  set -eu
  history="$1"; config="$2"; canary="$3"
  git init -q "${history}"
  cp -f "${config}" "${history}/.gitleaks.toml"
  printf "api_key = \"%s\"\n" "${canary}" > "${history}/settings.txt"
  git -C "${history}" add .gitleaks.toml settings.txt
  git -C "${history}" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "add settings"
  git -C "${history}" rm -q settings.txt
  git -C "${history}" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "remove settings"
' sh "${history}" "${repository_root}/.gitleaks.toml" "${canary_value}"
set +e
history_scan="$(cd "${history}" && bash "${repository_root}/scripts/hooks/run-without-git-env.sh" \
  bash "${repository_root}/scripts/security/run-gitleaks.sh" 2>&1)"
history_status=$?
set -e
if (( history_status == 0 )) || [[ "${history_scan}" != *"leaks found: 1"* ]]; then
  printf '%s\n' "${history_scan}" >&2
  echo "[hooks-test] ERROR: the full-history scan missed a credential in a removed commit." >&2
  exit 1
fi

# The pre-push hook also rejects machine-local paths anywhere in reachable
# history. Prove the audit passes a clean history, catches a path that exists
# only in a removed commit, and catches one introduced only by a merge commit.
local_path_value="/Us""ers/fixture-person/private/project"
run_local_path_audit() {
  (cd "$1" && bash "${repository_root}/scripts/hooks/run-without-git-env.sh" \
    bash "${repository_root}/scripts/security/run-local-path-audit.sh" 2>&1)
}
local_history="${temporary_directory}/local-path-history"
bash "${repository_root}/scripts/hooks/run-without-git-env.sh" sh -c '
  set -eu
  history="$1"
  git init -q -b main "${history}"
  commit() { git -C "${history}" -c rerere.enabled=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -q "$@"; }
  printf "clean\n" > "${history}/notes.txt"
  git -C "${history}" add notes.txt
  commit -m "clean baseline"
' sh "${local_history}"
if ! clean_audit="$(run_local_path_audit "${local_history}")"; then
  printf '%s\n' "${clean_audit}" >&2
  echo "[hooks-test] ERROR: the local-path audit rejected a clean history." >&2
  exit 1
fi
bash "${repository_root}/scripts/hooks/run-without-git-env.sh" sh -c '
  set -eu
  history="$1"; local_path="$2"
  commit() { git -C "${history}" -c rerere.enabled=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -q "$@"; }
  printf "build at %s\n" "${local_path}" > "${history}/notes.txt"
  commit -am "record a local path"
  printf "clean\n" > "${history}/notes.txt"
  commit -am "remove the local path"
' sh "${local_history}" "${local_path_value}"
set +e
removed_audit="$(run_local_path_audit "${local_history}")"
removed_status=$?
set -e
if (( removed_status == 0 )) || [[ "${removed_audit}" != *"record a local path"* ]]; then
  printf '%s\n' "${removed_audit}" >&2
  echo "[hooks-test] ERROR: the local-path audit missed a path in a removed commit." >&2
  exit 1
fi
merge_history="${temporary_directory}/local-path-merge"
bash "${repository_root}/scripts/hooks/run-without-git-env.sh" sh -c '
  set -eu
  history="$1"; local_path="$2"
  git init -q -b main "${history}"
  commit() { git -C "${history}" -c rerere.enabled=false -c user.name=Fixture -c user.email=fixture@example.invalid commit -q "$@"; }
  printf "base\n" > "${history}/notes.txt"
  git -C "${history}" add notes.txt
  commit -m "base"
  git -C "${history}" checkout -q -b side
  printf "side\n" > "${history}/notes.txt"
  commit -am "side change"
  git -C "${history}" checkout -q main
  printf "main\n" > "${history}/notes.txt"
  commit -am "main change"
  git -C "${history}" -c rerere.enabled=false merge -q side >/dev/null 2>&1 || true
  printf "resolved at %s\n" "${local_path}" > "${history}/notes.txt"
  git -C "${history}" add notes.txt
  commit --no-edit -m "merge side with a local path in the resolution"
' sh "${merge_history}" "${local_path_value}"
set +e
merge_audit="$(run_local_path_audit "${merge_history}")"
merge_status=$?
set -e
if (( merge_status == 0 )) || [[ "${merge_audit}" != *"merge side with a local path"* ]]; then
  printf '%s\n' "${merge_audit}" >&2
  echo "[hooks-test] ERROR: the local-path audit missed a path introduced by a merge resolution." >&2
  exit 1
fi

# From a linked worktree Git exports an absolute GIT_DIR to hooks. Checks that make
# their own repositories must not touch the repository that variable points at.
victim="${temporary_directory}/victim"
git init -q "${victim}"
git -C "${victim}" -c user.name=Victim -c user.email=victim@example.invalid \
  commit -q --allow-empty -m baseline
victim_config="$(cat "${victim}/.git/config")"
victim_head="$(git -C "${victim}" rev-parse HEAD)"
mkdir "${temporary_directory}/work"
(
  cd "${temporary_directory}/work"
  GIT_DIR="${victim}/.git" GIT_INDEX_FILE="${victim}/.git/index" \
    bash "${repository_root}/scripts/hooks/run-without-git-env.sh" \
    sh -c 'git init -q fixture && git -C fixture config user.name Leak'
)
# Python tests that make fixture repositories call fixture_git.isolate() first.
# Without it, the init, config, and commit below land in the victim repository.
(
  cd "${repository_root}"
  GIT_DIR="${victim}/.git" GIT_INDEX_FILE="${victim}/.git/index" \
    python3 - "${temporary_directory}/isolated-fixture" <<'PY'
import subprocess
import sys

sys.path.insert(0, "scripts/lib")
import fixture_git

fixture_git.isolate("Fixture", "fixture@example.invalid")
fixture = sys.argv[1]
subprocess.run(["git", "init", "-q", fixture], check=True)
subprocess.run(["git", "-C", fixture, "config", "core.fixture", "true"], check=True)
subprocess.run(["git", "-C", fixture, "commit", "-q", "--allow-empty", "-m", "fixture"], check=True)
PY
)
if [[ "$(cat "${victim}/.git/config")" != "${victim_config}" ]] \
  || [[ "$(git -C "${victim}" rev-parse HEAD)" != "${victim_head}" ]]; then
  echo "[hooks-test] ERROR: a fixture Git command changed the repository named by GIT_DIR." >&2
  exit 1
fi

echo "[hooks-test] Positive and negative hook tests passed."
