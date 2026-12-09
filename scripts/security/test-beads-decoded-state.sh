#!/usr/bin/env bash
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"
if ! command -v jq >/dev/null 2>&1; then
  echo "[beads-decoded-test] ERROR: jq is required." >&2
  exit 1
fi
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
failures=0
# Each case is the text someone typed into a Beads field. The scanner reads that
# text as bd writes it, which is JSON: jq encodes the record the same way, so a
# backslash in the text is two backslashes in the fixture. bd's Go encoder also
# writes <, > and & as \u003c, \u003e and \u0026, so jq's output is changed to match.
scan_description() {
  fixture_number=$((fixture_number + 1))
  local fixture="${temporary_directory}/case-${fixture_number}.jsonl"
  jq -cn --arg description "working dir $1" '{id: "example-case", description: $description}' \
    | sed -e 's/</\\u003c/g' -e 's/>/\\u003e/g' -e 's/&/\\u0026/g' > "${fixture}"
  bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${fixture}" >/dev/null 2>&1
}
expect_accepted() {
  if ! scan_description "$1"; then
    echo "[beads-decoded-test] ERROR: fixture was rejected: $2" >&2
    failures=$((failures + 1))
  fi
}
expect_rejected() {
  if scan_description "$1"; then
    echo "[beads-decoded-test] ERROR: identifying path fixture was accepted: $2" >&2
    failures=$((failures + 1))
  fi
}
# A line the scanner reads exactly as given, without JSON encoding.
scan_raw_line() {
  fixture_number=$((fixture_number + 1))
  local fixture="${temporary_directory}/case-${fixture_number}.jsonl"
  printf '%s\n' "$1" > "${fixture}"
  bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${fixture}" >/dev/null 2>&1
}
expect_raw_line_accepted() {
  if ! scan_raw_line "$1"; then
    echo "[beads-decoded-test] ERROR: fixture was rejected: $2" >&2
    failures=$((failures + 1))
  fi
}
expect_raw_line_rejected() {
  if scan_raw_line "$1"; then
    echo "[beads-decoded-test] ERROR: identifying path fixture was accepted: $2" >&2
    failures=$((failures + 1))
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
expect_rejected "${windows_users}"'example\project' "real Windows user folder (JSON doubles each backslash)"
expect_rejected "${mac_users}example/.../project" "elision after the user name"
expect_rejected "${mac_temp}ab/.../T/example-plugin" "elision after the first temporary-folder segment"
expect_rejected "${mac_users}...example/project" "segment that only starts with three dots"
expect_rejected "${mac_users}..../project" "segment of four dots"
expect_rejected "${mac_users}../example/project" "segment of two dots"
expect_rejected "${mac_temp}...${linux_home}example/project" "real home directory after an elided prefix"
expect_rejected "${mac_users}.../a and ${mac_users}example/b" "real path beside an elided path"

# The elision rule holds for every spelling of a prefix. Which spellings are
# machine-local paths at all is tested for all three path checks in
# scripts/security/test-local-path-patterns.sh.
windows_users_slashes='C:/Us''ers/'
expect_rejected "${windows_users}"'...\a and '"${windows_users}"'example\b' "real Windows path beside an elided one"
expect_accepted "${windows_users_slashes}.../workspace/project" "elided Windows user folder with forward slashes"
expect_accepted 'C:\Us''ers/...\workspace' "elided Windows user folder with mixed separators"
expect_accepted 'c:\us''ers\...\workspace' "elided Windows user folder in lowercase"

# A path copied from JSON whose encoder escapes each slash, as PHP's
# json_encode does by default.
escaped_mac_users='\/Us''ers\/'
escaped_mac_private_temp='\/private\/var\/fol''ders\/'
expect_rejected "${escaped_mac_users}...\/a and ${escaped_mac_users}example\/b" "escaped real path beside an escaped elided path"
expect_accepted "${escaped_mac_users}...\/workspace\/project" "elided macOS user folder with escaped slashes"
expect_accepted "${escaped_mac_private_temp}...\/example-plugin" "elided private macOS temporary folder with escaped slashes"

# The scanner also reads lines that were not written by a JSON encoder.
expect_raw_line_rejected '{"id":"example-case","description":"working dir C:\Us''ers\example\project"}' "single backslashes, not JSON-encoded"
expect_raw_line_rejected '{"id":"example-case","description":"working dir '"${escaped_mac_users}"'example\/project"}' "JSON that escapes each slash"

# A whole segment that is an angle-bracket placeholder of lowercase letters,
# digits or hyphens, right after the prefix, names nobody, like "...".
expect_accepted "${mac_users}<you>/project" "placeholder after the macOS user folder"
expect_accepted "${linux_home}<user-1>/project" "placeholder with a digit and a hyphen after the Linux home"
expect_accepted "${mac_temp}<id>/T/example-plugin" "placeholder after the macOS temporary folder"
expect_accepted "${windows_users}"'<you>\project' "placeholder after the Windows user folder"
expect_accepted "${windows_users_slashes}<you>/project" "placeholder after the Windows user folder with forward slashes"
expect_accepted 'c:\us''ers/<you>\project' "placeholder after a lowercase Windows user folder with mixed separators"
expect_accepted "${escaped_mac_users}<you>\/project" "placeholder after the macOS user folder with escaped slashes"
expect_accepted "${mac_users}<you>" "placeholder at the end of the text"
expect_accepted "see ${mac_users}<you>/a and ${linux_home}.../b" "placeholder and elided path in one record"
expect_raw_line_accepted '{"id":"example-case","description":"working dir '"${mac_users}"'<you>/project"}' "raw placeholder, not escaped by a Go encoder"
expect_rejected "${mac_users}<you>x/project" "text after the placeholder in the same segment"
expect_rejected "${mac_users}example/<you>/project" "placeholder after the user name"
expect_rejected "${mac_users}<You>/project" "placeholder with an uppercase letter"
expect_rejected "${mac_users}<>/project" "empty placeholder"
expect_rejected "${mac_users}<you>/a and ${mac_users}example/b" "real path beside a placeholder path"
expect_rejected "${mac_temp}<id>${linux_home}example/project" "real home directory after a placeholder"
expect_rejected "${windows_users}"'<you>example\project' "Windows user name attached to a placeholder"

if [[ "${failures}" != "0" ]]; then
  echo "[beads-decoded-test] ERROR: ${failures} of ${fixture_number} path fixtures failed." >&2
  exit 1
fi

secret_fixture="${temporary_directory}/secret.jsonl"
canary_value="z9Qp2Lm8Vx4Nc7Rt""1Ks6Yw3Hb0Df5GjU"
printf '{"id":"example-3","api_key":"%s"}\n' "${canary_value}" > "${secret_fixture}"
if bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${secret_fixture}" >/dev/null 2>&1; then
  echo "[beads-decoded-test] ERROR: synthetic credential fixture was accepted." >&2
  exit 1
fi

echo "[beads-decoded-test] Safe, elided-path, machine-path, and credential fixtures passed."
