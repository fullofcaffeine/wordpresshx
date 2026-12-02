#!/usr/bin/env bash
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"

bash "${repository_root}/scripts/ci/check-security-tooling.sh"
bash "${repository_root}/scripts/lint/hx-format-guard.sh" --tool-only
bash "${repository_root}/scripts/lint/local-path-guard-staged.sh" --self-test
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
(
  cd "${repository_root}"
  GIT_DIR="${victim}/.git" GIT_INDEX_FILE="${victim}/.git/index" \
    python3 scripts/generated-output-vcs/test-policy.py >/dev/null
)
if [[ "$(cat "${victim}/.git/config")" != "${victim_config}" ]] \
  || [[ "$(git -C "${victim}" rev-parse HEAD)" != "${victim_head}" ]]; then
  echo "[hooks-test] ERROR: a fixture Git command changed the repository named by GIT_DIR." >&2
  exit 1
fi

echo "[hooks-test] Positive and negative hook tests passed."
