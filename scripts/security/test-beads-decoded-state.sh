#!/usr/bin/env bash
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"
temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-beads-decoded-test.XXXXXX")"
cleanup() {
  rm -rf "${temporary_directory}"
}
trap cleanup EXIT

safe_fixture="${temporary_directory}/safe.jsonl"
printf '%s\n' '{"id":"example-1","description":"ordinary public test value"}' > "${safe_fixture}"
bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${safe_fixture}"

local_path_fixture="${temporary_directory}/local-path.jsonl"
local_path="/Us""ers/example/private/project"
printf '{"id":"example-2","description":"%s"}\n' "${local_path}" > "${local_path_fixture}"
if bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${local_path_fixture}" >/dev/null 2>&1; then
  echo "[beads-decoded-test] ERROR: machine-local path fixture was accepted." >&2
  exit 1
fi

# An explicitly elided path is accepted: the segment right after the machine-local
# prefix is exactly "...", so the text names no user and no machine.
mac_users="/Us""ers/"
linux_home="/ho""me/"
mac_temp="/var/fol""ders/"
mac_private_temp="/private/var/fol""ders/"
windows_users='C:\Us''ers\'
fixture_number=0
scan_description() {
  fixture_number=$((fixture_number + 1))
  local fixture="${temporary_directory}/case-${fixture_number}.jsonl"
  printf '{"id":"example-case","description":"working dir %s"}\n' "$1" > "${fixture}"
  bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${fixture}" >/dev/null 2>&1
}
expect_accepted() {
  if ! scan_description "$1"; then
    echo "[beads-decoded-test] ERROR: elided path fixture was rejected: $2" >&2
    exit 1
  fi
}
expect_rejected() {
  if scan_description "$1"; then
    echo "[beads-decoded-test] ERROR: identifying path fixture was accepted: $2" >&2
    exit 1
  fi
}

expect_accepted "${mac_temp}.../example-plugin/first/.wphx/runtime" "elided macOS temporary folder"
expect_accepted "${mac_private_temp}.../example-plugin/runtime" "elided private macOS temporary folder"
expect_accepted "${mac_users}.../workspace/project" "elided macOS user folder"
expect_accepted "${linux_home}.../workspace/project" "elided Linux home"
expect_accepted "${windows_users}"'...\workspace\project' "elided Windows user folder"
expect_accepted "${mac_temp}..." "elided prefix at the end of the text"
expect_accepted "see ${mac_users}.../a and ${linux_home}.../b" "two elided paths in one record"

expect_rejected "${mac_users}example/private/project" "real macOS user folder"
expect_rejected "${linux_home}example" "real Linux home directory"
expect_rejected "${mac_temp}ab/xyz123/T/example-plugin" "real macOS temporary folder"
expect_rejected "${mac_private_temp}ab/xyz123/T/example-plugin" "real private macOS temporary folder"
expect_rejected "${windows_users}"'example\project' "real Windows user folder"
expect_rejected "${mac_users}example/.../project" "elision after the user name"
expect_rejected "${mac_temp}ab/.../T/example-plugin" "elision after the first temporary-folder segment"
expect_rejected "${mac_users}...example/project" "segment that only starts with three dots"
expect_rejected "${mac_users}..../project" "segment of four dots"
expect_rejected "${mac_users}../example/project" "segment of two dots"
expect_rejected "${mac_temp}...${linux_home}example/project" "real home directory after an elided prefix"
expect_rejected "${mac_users}.../a and ${mac_users}example/b" "real path beside an elided path"

secret_fixture="${temporary_directory}/secret.jsonl"
canary_value="z9Qp2Lm8Vx4Nc7Rt""1Ks6Yw3Hb0Df5GjU"
printf '{"id":"example-3","api_key":"%s"}\n' "${canary_value}" > "${secret_fixture}"
if bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${secret_fixture}" >/dev/null 2>&1; then
  echo "[beads-decoded-test] ERROR: synthetic credential fixture was accepted." >&2
  exit 1
fi

echo "[beads-decoded-test] Safe, elided-path, machine-path, and credential fixtures passed."
